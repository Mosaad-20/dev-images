# OSV-Scanner: known vulnerabilities (and known malicious packages) in lock
# files, from the OSV.dev database.
#
# The official image, pinned by tag and digest (Dependabot updates the pins),
# made clean: Alpine's security updates, the osv-scanner binary rebuilt from
# the same release with the current Go and patched dependencies, and without
# the Go toolchain the image ships for Go call analysis (not available here).

# The release in the last FROM line; the build stops if they differ.
ARG OSV_SCANNER_VERSION=v2.7.1

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS build
ARG OSV_SCANNER_VERSION
# Dependencies with known vulnerabilities, at the first versions that fix them.
ARG GO_UPGRADES="golang.org/x/net@v0.65.0 golang.org/x/crypto@v0.62.0 go.opentelemetry.io/otel/trace@v1.47.0"
ENV GOTOOLCHAIN=local CGO_ENABLED=0
WORKDIR /src
# The module's source from the Go module proxy (checked against sum.golang.org),
# built as the official release is (go version -m on its binary).
RUN dir="$(go mod download -json "github.com/google/osv-scanner/v2@${OSV_SCANNER_VERSION}" | grep '"Dir"' | cut -d '"' -f 4)" \
    && cp -R "$dir/." . && chmod -R u+w . \
    && go get ${GO_UPGRADES} \
    # OpenTelemetry 1.47 imports a package of a module the release didn't need.
    && go mod tidy \
    && go build -trimpath -o /out/osv-scanner ./cmd/osv-scanner \
    && /out/osv-scanner --version | grep -qx "osv-scanner version: ${OSV_SCANNER_VERSION#v}"

FROM ghcr.io/google/osv-scanner:v2.7.1@sha256:a70ffffc2bfd33482953e5d6b64c6fcdb30239717a07b0f0d3ab2859ce3e4cde
ARG OSV_SCANNER_VERSION
RUN if ! /osv-scanner --version | grep -qx "osv-scanner version: ${OSV_SCANNER_VERSION#v}"; then \
        echo "images/osv-scanner/Dockerfile: set OSV_SCANNER_VERSION to the image's release ($(/osv-scanner --version | head -n 1))" >&2; exit 1; \
    fi \
    && apk upgrade --no-cache \
    && rm -rf /usr/local/go
COPY --from=build /out/osv-scanner /osv-scanner
