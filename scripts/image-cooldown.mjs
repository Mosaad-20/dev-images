// Image cooldown (the CI workflow): every container image a pull request adds
// or changes (a FROM line in a Dockerfile) must have been created at least 7
// days earlier, so a malicious or broken release is usually pulled before we
// take it.
//
// Dependabot's own cooldown (.github/dependabot.yml) doesn't cover this: it
// skips images on registries without a verified publication date, such as
// ghcr.io and mcr.microsoft.com ("No verified registry publication date
// source ... skipping cooldown" in its job log). The date checked here is the
// `created` time in the image's configuration, read from its registry without
// logging in (the images are public).
//
// Usage: node scripts/image-cooldown.mjs <base ref>

import { execFileSync } from "node:child_process";
import { pathToFileURL } from "node:url";

export const COOLDOWN_DAYS = 7;
const DAY = 24 * 60 * 60 * 1000;
const ACCEPT = [
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
].join(", ");

/** The image references on the lines a diff adds: FROM lines and compose image: lines. */
export function changedImages(diff) {
    const refs = new Set();
    for (const line of diff.split("\n")) {
        if (!line.startsWith("+") || line.startsWith("+++")) continue;
        const match = /^\+\s*(?:FROM\s+(?:--platform=\S+\s+)?(\S+)|image:\s*["']?([^\s"'#]+))/i.exec(line);
        const ref = match?.[1] ?? match?.[2];
        if (ref) refs.add(ref);
    }
    return [...refs];
}

/** What to do with a reference: check it, skip it (a build stage), or refuse it. */
export function classify(ref) {
    if (ref.includes("@sha256:")) return "check";
    // A build stage (FROM node AS build ... FROM build) or a locally built name.
    if (!ref.includes("/") && !ref.includes(":")) return "local";
    return "unpinned";
}

/** Registry host, repository path and digest of a pinned reference. */
export function parseRef(ref) {
    const [name, digest] = ref.split("@");
    const slash = name.lastIndexOf("/");
    const colon = name.indexOf(":", slash + 1);
    const repo = colon === -1 ? name : name.slice(0, colon);
    const first = repo.split("/")[0];
    let host = "registry-1.docker.io";
    let path = repo;
    if (repo.includes("/") && (first.includes(".") || first.includes(":") || first === "localhost")) {
        host = first === "docker.io" ? host : first;
        path = repo.slice(first.length + 1);
    }
    if (host === "registry-1.docker.io" && !path.includes("/")) path = `library/${path}`;
    return { host, path, digest };
}

/** null if the image is old enough, or why it isn't. */
export function verdict(ref, created, now = new Date(), days = COOLDOWN_DAYS) {
    const ready = new Date(created.getTime() + days * DAY);
    if (ready <= now) return null;
    return `${ref} was created on ${created.toISOString().slice(0, 10)}; it can be taken from ${ready.toISOString().slice(0, 10)} (${days}-day cooldown).`;
}

/** GET from a registry, with an anonymous token when it asks for one. */
async function registryGet(host, path, accept) {
    const url = `https://${host}/v2/${path}`;
    let response = await fetch(url, { headers: { Accept: accept } });
    if (response.status === 401) {
        const challenge = response.headers.get("www-authenticate") ?? "";
        const params = Object.fromEntries([...challenge.matchAll(/(\w+)="([^"]*)"/g)].map(m => [m[1], m[2]]));
        if (!params.realm) throw new Error(`${url}: HTTP 401 without a token service`);
        const tokenUrl = new URL(params.realm);
        if (params.service) tokenUrl.searchParams.set("service", params.service);
        if (params.scope) tokenUrl.searchParams.set("scope", params.scope);
        const tokenResponse = await fetch(tokenUrl);
        if (!tokenResponse.ok) throw new Error(`${tokenUrl.origin}: token HTTP ${tokenResponse.status}`);
        const { token, access_token: accessToken } = await tokenResponse.json();
        response = await fetch(url, { headers: { Accept: accept, Authorization: `Bearer ${token ?? accessToken}` } });
    }
    if (!response.ok) throw new Error(`${url}: HTTP ${response.status}`);
    return response;
}

/** When the image was created, from its configuration (linux/amd64 for a multi-platform image). */
export async function imageCreated(ref) {
    const { host, path, digest } = parseRef(ref);
    let manifest = await (await registryGet(host, `${path}/manifests/${digest}`, ACCEPT)).json();
    if (Array.isArray(manifest.manifests)) {
        const entry = manifest.manifests.find(m => m.platform?.os === "linux" && m.platform?.architecture === "amd64")
            ?? manifest.manifests[0];
        manifest = await (await registryGet(host, `${path}/manifests/${entry.digest}`, ACCEPT)).json();
    }
    const config = await (await registryGet(host, `${path}/blobs/${manifest.config.digest}`, "*/*")).json();
    const created = new Date(config.created ?? "");
    if (Number.isNaN(created.getTime())) throw new Error(`${ref}: the image has no creation date`);
    return created;
}

async function main(base) {
    if (!base) throw new Error("usage: node scripts/image-cooldown.mjs <base ref>");
    const diff = execFileSync("git", ["diff", "--unified=0", `${base}...HEAD`, "--", "*Dockerfile", "compose.yaml"], { encoding: "utf8" });
    const refs = changedImages(diff);
    const problems = [];
    for (const ref of refs) {
        const kind = classify(ref);
        if (kind === "local") {
            console.log(`skip   ${ref} (a build stage)`);
        } else if (kind === "unpinned") {
            problems.push(`${ref} isn't pinned by digest (AGENTS.md).`);
        } else {
            const created = await imageCreated(ref);
            const problem = verdict(ref, created);
            console.log(`${problem ? "young " : "ok     "}${ref} (created ${created.toISOString()})`);
            if (problem) problems.push(problem);
        }
    }
    if (refs.length === 0) console.log("No container images added or changed.");
    for (const problem of problems) console.log(`::error title=Image cooldown::${problem}`);
    return problems.length === 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
    main(process.argv[2]).then(ok => process.exit(ok ? 0 : 1), err => {
        console.log(`::error title=Image cooldown::${err.message}`);
        process.exit(1);
    });
}
