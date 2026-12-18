# Gitleaks: secrets anywhere in a git repository's history.
#
# The official image, pinned by tag and digest (Dependabot updates the pins),
# made clean: Alpine's security updates, and the gitleaks binary rebuilt from
# the same release with the current Go and patched dependencies (the official
# binary is built with Go 1.24).

# The release in the last FROM line; the build stops if they differ.
ARG GITLEAKS_VERSION=v8.30.1

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS build
ARG GITLEAKS_VERSION
# Dependencies with known vulnerabilities, at the first versions that fix them.
ARG GO_UPGRADES="golang.org/x/crypto@v0.55.0 golang.org/x/text@v0.41.0 github.com/klauspost/compress@v1.20.2"
ENV GOTOOLCHAIN=local CGO_ENABLED=0
WORKDIR /src
# The module's source from the Go module proxy (checked against sum.golang.org),
# built as the official release is (go version -m on its binary).
RUN dir="$(go mod download -json "github.com/zricethezav/gitleaks/v8@${GITLEAKS_VERSION}" | grep '"Dir"' | cut -d '"' -f 4)" \
    && cp -R "$dir/." . && chmod -R u+w . \
    && go get ${GO_UPGRADES} \
    && go mod tidy \
    && go build -trimpath -ldflags "-s -w -X github.com/zricethezav/gitleaks/v8/version.Version=${GITLEAKS_VERSION}" -o /out/gitleaks . \
    && test "$(/out/gitleaks version)" = "${GITLEAKS_VERSION}"

FROM ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f
ARG GITLEAKS_VERSION
RUN if [ "$(gitleaks version)" != "${GITLEAKS_VERSION}" ]; then \
        echo "images/gitleaks/Dockerfile: set GITLEAKS_VERSION to $(gitleaks version), the image's release" >&2; exit 1; \
    fi \
    && apk upgrade --no-cache
COPY --from=build /out/gitleaks /usr/bin/gitleaks
