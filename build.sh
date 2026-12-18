#!/usr/bin/env bash
# Builds the images in images/, checks each with Trivy, and pushes them to
# ghcr.io/mosaad-20/dev-images/<image> (README).
#
#   ./build.sh build [image ...]   build with today's fixes (no cache), then check
#   ./build.sh publish             build and check all, then push (clean, pushed main only)
#   ./build.sh check               how old the local images are
#   ./build.sh audit               check the published images (CI, weekly)
#   ./build.sh secrets             Gitleaks on this repository's history
#
# The check fails an image with any secret in it, or any HIGH or CRITICAL
# vulnerability that has a fix (accepted ones are in .trivyignore.yaml, each
# with its reason and an expiry date). Nothing is pushed unless every image
# passes. The push logs in to ghcr.io with gh's token (scope write:packages)
# and logs out when it's done, so no token stays in ~/.docker/config.json.
set -euo pipefail
cd "$(dirname "$0")"

REGISTRY=ghcr.io/mosaad-20/dev-images
SOURCE=https://github.com/Mosaad-20/dev-images
MAX_AGE_DAYS=7
# trivy first: it checks the others.
ALL=(trivy node semgrep osv-scanner gitleaks)

die() { echo "build.sh: $*" >&2; exit 1; }

# The release of an image: the tag of the last FROM line in its Dockerfile.
version() {
    grep -E '^FROM ' "images/$1/Dockerfile" | tail -n 1 | sed -E 's/^FROM [^:]+:([^@ ]+)@.*/\1/'
}

ref() { echo "$REGISTRY/$1:$(version "$1")"; }

build() {
    local name=$1 created revision
    [ -f "images/$name/Dockerfile" ] || die "no images/$name/Dockerfile"
    created=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    revision=$(git rev-parse HEAD 2>/dev/null || echo unknown)
    echo "── build $name ($(version "$name"))"
    docker build --pull --no-cache --quiet \
        --label "org.opencontainers.image.source=$SOURCE" \
        --label "org.opencontainers.image.revision=$revision" \
        --label "org.opencontainers.image.created=$created" \
        --label "org.opencontainers.image.version=$(version "$name")" \
        --label "org.opencontainers.image.licenses=MIT" \
        -t "$(ref "$name")" "images/$name" >/dev/null
}

# Trivy, from the image just built, on a saved copy of the image (no Docker
# socket in the scanner). Prints a summary; fails on a secret or a fixable
# HIGH/CRITICAL vulnerability that .trivyignore.yaml doesn't accept.
check() {
    local name=$1 dir status=0
    dir=$(mktemp -d)
    docker save -o "$dir/image.tar" "$(ref "$name")"
    docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
        -v "$dir:/scan" -v "$PWD/.trivyignore.yaml:/ignore.yaml:ro" \
        -v dev-images-trivy-cache:/cache \
        "$(ref trivy)" image --cache-dir /cache --input /scan/image.tar \
        --scanners vuln,secret --ignorefile /ignore.yaml \
        --format json --output /scan/report.json --quiet
    python3 -I - "$dir/report.json" "$name" <<'EOF' || status=$?
import json, sys
report, name = json.load(open(sys.argv[1])), sys.argv[2]
seen, total, high, blocking, secrets = set(), 0, 0, [], []
for result in report.get("Results", []):
    for v in result.get("Vulnerabilities") or []:
        key = (v["VulnerabilityID"], v["PkgName"], v.get("InstalledVersion"))
        if key in seen:
            continue
        seen.add(key)
        total += 1
        if v["Severity"] in ("HIGH", "CRITICAL"):
            high += 1
            if v.get("FixedVersion"):
                blocking.append(f'{v["Severity"]} {v["VulnerabilityID"]} {v["PkgName"]} {v.get("InstalledVersion")} → {v["FixedVersion"]}')
    for s in result.get("Secrets") or []:
        secrets.append(f'{s.get("RuleID")} in {result.get("Target")}')
print(f"   {name}: {total} vulnerabilities, {high} HIGH/CRITICAL, {len(blocking)} of them fixable; {len(secrets)} secrets")
for line in blocking + secrets:
    print("     ✗ " + line)
sys.exit(1 if blocking or secrets else 0)
EOF
    rm -rf "$dir"
    return "$status"
}

build_and_check() {
    local name failed=()
    build trivy
    for name in "$@"; do
        [ "$name" = trivy ] || build "$name"
    done
    echo "── check (Trivy $(version trivy))"
    for name in "$@"; do
        check "$name" || failed+=("$name")
    done
    [ ${#failed[@]} -eq 0 ] || die "not clean: ${failed[*]} (fix the Dockerfile, or accept with a reason in .trivyignore.yaml)"
}

publish() {
    local name date user dated digest
    [ -z "$(git status --porcelain)" ] || die "commit or stash your changes first: images are published from main as it is on GitHub"
    [ "$(git branch --show-current)" = main ] || die "switch to main first"
    git fetch -q origin main
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main isn't the same as origin/main; pull or push first"
    build_and_check "${ALL[@]}"

    user=$(gh api user --jq .login)
    trap 'docker logout ghcr.io >/dev/null 2>&1 || true' EXIT
    gh auth token | docker login ghcr.io -u "$user" --password-stdin >/dev/null \
        || die "couldn't log in to ghcr.io (gh auth refresh -h github.com -s write:packages)"
    date=$(date -u +%Y%m%d)
    echo "── push to $REGISTRY"
    for name in "${ALL[@]}"; do
        dated="$(ref "$name")-$date"
        docker tag "$(ref "$name")" "$dated"
        docker push --quiet "$dated" >/dev/null
        docker push --quiet "$(ref "$name")" >/dev/null
        digest=$(docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$dated" | grep "^$REGISTRY/$name@" | head -n 1 | cut -d @ -f 2)
        echo "   $dated@$digest"
    done
    echo "Pin these in each project (image: <name>:<tag>@<digest>)."
}

# The published images, pulled from ghcr.io (public, no login) and checked the
# same way: a failure means it's time for ./build.sh publish.
audit() {
    local name failed=()
    for name in "${ALL[@]}"; do
        docker pull --quiet "$(ref "$name")" >/dev/null
    done
    echo "── check the published images (Trivy $(version trivy))"
    for name in "${ALL[@]}"; do
        check "$name" || failed+=("$name")
    done
    [ ${#failed[@]} -eq 0 ] || die "published images need a refresh: ${failed[*]} (./build.sh publish)"
}

# Gitleaks (the local image, built if missing) on every commit of this
# repository, so a token committed by mistake is caught before it's pushed.
secrets() {
    docker image inspect "$(ref gitleaks)" >/dev/null 2>&1 || build gitleaks
    docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
        -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/src \
        -v "$PWD:/src:ro" "$(ref gitleaks)" git --no-banner --redact --exit-code=1 /src
}

status() {
    local name created age now stale=0
    now=$(date +%s)
    for name in "${ALL[@]}"; do
        created=$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.created"}}' "$(ref "$name")" 2>/dev/null || true)
        if [ -z "$created" ]; then
            echo "   $name: not built"; stale=1; continue
        fi
        age=$(( (now - $(date -d "$created" +%s)) / 86400 ))
        echo "   $name ($(version "$name")): built $age days ago"
        [ "$age" -le "$MAX_AGE_DAYS" ] || stale=1
    done
    [ "$stale" -eq 0 ] || echo "Older than $MAX_AGE_DAYS days or missing: ./build.sh publish"
}

case "${1:-}" in
    build) shift; if [ $# -eq 0 ]; then set -- "${ALL[@]}"; fi; build_and_check "$@" ;;
    publish) publish ;;
    check) status ;;
    audit) audit ;;
    secrets) secrets ;;
    *) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
