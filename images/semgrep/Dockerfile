# Semgrep: static analysis (SAST).
#
# The official image, pinned by tag and digest (Dependabot updates the pin),
# made clean: Alpine's security updates, and mcp 1.30.0. Semgrep pins mcp
# 1.29.0, which has known vulnerabilities fixed in 1.30.0; only `semgrep mcp`
# (its MCP server) uses it, never `semgrep scan`. Remove the mcp line when a
# Semgrep release requires 1.30.0 or newer.
FROM semgrep/semgrep:1.189.0@sha256:2408c330d17e5454690bb878ecbe48161ca20dca131c763128f0dc4b01e27d40

RUN apk upgrade --no-cache \
    && pip install --no-cache-dir --no-deps --break-system-packages mcp==1.30.0
