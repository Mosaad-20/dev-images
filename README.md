# dev-images

Clean container images for development and CI: the official images of the
tools below, rebuilt with today's security fixes and checked with Trivy before
they're published to `ghcr.io/mosaad-20/dev-images/<image>`.

| Image | Based on | Made clean by |
| --- | --- | --- |
| `node` | `node:24-trixie-slim` | Debian's security updates; git; npm cache in `/npm-cache` for any user |
| `semgrep` | `semgrep/semgrep` | Alpine's security updates; patched `mcp` |
| `trivy` | `ghcr.io/aquasecurity/trivy` | Alpine's security updates; trivy rebuilt with the current Go and patched dependencies |
| `osv-scanner` | `ghcr.io/google/osv-scanner` | the same, without the Go toolchain the image ships |
| `gitleaks` | `ghcr.io/gitleaks/gitleaks` | the same (the official binary is built with Go 1.24) |

Each image is tagged with the upstream release (`trivy:0.77.0`) and with the
release and the build date (`trivy:0.77.0-20261218`).

## Use

Pin an image by digest, so a new build reaches a project only through a
reviewed change. The images are public: no login is needed, locally or in CI.

```yaml
services:
  trivy:
    image: ghcr.io/mosaad-20/dev-images/trivy:0.77.0-20261218@sha256:<digest>
```

`./build.sh publish` prints the tag and digest of each image it pushes.

## Build and publish

Images are built and published from a maintainer's computer, never from CI.
You need Docker, git and the GitHub CLI.

```sh
./build.sh build [image ...]   # build with today's fixes (no cache), then check
./build.sh publish             # build and check all, then push
./build.sh check               # how old the local images are
./build.sh audit               # check the published images
./build.sh secrets             # Gitleaks on this repository's history
git config core.hooksPath .githooks   # once per clone: Gitleaks before every push
```

The check fails an image with **any secret** in it, or any **HIGH or CRITICAL
vulnerability that has a fix**. Accept one only when it can't be fixed yet, in
`.trivyignore.yaml`, with the reason and an expiry date. `publish` pushes
nothing unless every image passes, and only from a clean `main` that matches
GitHub, so every image comes from a reviewed commit. It logs in to ghcr.io
with the GitHub CLI's token (`gh auth refresh -h github.com -s write:packages`
once) and logs out when it's done.

Refresh the images about once a week, or when the Monday CI run of the
published images fails.

## Security

This repository and its images are public, so a token must never reach either:

- GitHub's secret scanning and push protection are on, and Gitleaks runs before
  every push (`.githooks/pre-push`) and in CI.
- No Dockerfile copies files from the build machine, and no build argument
  carries a secret; Trivy scans every layer for secrets before a push.
- CI has no secrets: it builds and checks only, with a read-only token.
  Workflows on pull requests from outside contributors need approval to run.

## Updates

Dependabot proposes new upstream images and GitHub Actions weekly, 7 days
after their release. It can't tell when an image on ghcr.io was published, so
the **Image cooldown** check (`scripts/image-cooldown.mjs`) fails a pull
request that adds an image created less than 7 days ago. A new Gitleaks, Trivy or OSV-Scanner release also needs
the `*_VERSION` argument in its Dockerfile: the build stops until they match.
Go dependencies with known vulnerabilities are listed in `GO_UPGRADES`, at the
first versions that fix them.

## License

The Dockerfiles and scripts are under the MIT License (LICENSE). The images
contain the tools above, each under its own license.
