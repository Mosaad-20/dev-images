# Trivy: known vulnerabilities, secrets and misconfigurations. build.sh also
# uses it to check every image here.
#
# The official image, pinned by tag and digest (Dependabot updates the pins),
# made clean: Alpine's security updates, and the trivy binary rebuilt from the
# same release with the current Go and patched dependencies. Pulled from
# GitHub's registry: the malicious Trivy images of March 2026 (v0.69.5 and
# v0.69.6) were published on Docker Hub.

# The release in the last FROM line; the build stops if they differ.
ARG TRIVY_VERSION=v0.77.0

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS build
ARG TRIVY_VERSION
# Dependencies with known vulnerabilities, at the first versions that fix them.
ARG GO_UPGRADES="golang.org/x/net@v0.64.0"
ENV GOTOOLCHAIN=local CGO_ENABLED=0
WORKDIR /src
# The module's source from the Go module proxy (checked against sum.golang.org),
# built as the official release is (go version -m on its binary).
RUN dir="$(go mod download -json "github.com/aquasecurity/trivy@${TRIVY_VERSION}" | grep '"Dir"' | cut -d '"' -f 4)" \
    && cp -R "$dir/." . && chmod -R u+w . \
    && go get ${GO_UPGRADES} \
    && go build -trimpath -ldflags "-s -w -X github.com/aquasecurity/trivy/pkg/version/app.ver=${TRIVY_VERSION#v}" -o /out/trivy ./cmd/trivy \
    && /out/trivy --version | grep -qx "Version: ${TRIVY_VERSION#v}"

FROM ghcr.io/aquasecurity/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36
ARG TRIVY_VERSION
RUN if ! trivy --version | grep -qx "Version: ${TRIVY_VERSION#v}"; then \
        echo "images/trivy/Dockerfile: set TRIVY_VERSION to the image's release ($(trivy --version | head -n 1))" >&2; exit 1; \
    fi \
    && apk upgrade --no-cache \
    # A cache directory writable by any user, for containers run as the host user.
    && install -d -m 1777 /cache
COPY --from=build /out/trivy /usr/local/bin/trivy
