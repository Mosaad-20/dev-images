# Node.js 24 for development containers: npm ci, builds, tests, watchers.
#
# The official slim image, pinned by tag and digest (Dependabot updates the
# pin), with Debian's security updates and git (for tests that create
# repositories, and npm dependencies from git). npm's cache is /npm-cache,
# writable by any user, so containers can run as the host user (a new volume
# mounted there takes these permissions).
FROM node:24.24.0-trixie-slim@sha256:dba4ec110a0d6a2f5c030319586a231e634325e344b80577e25f9cbf303aa6f7

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends git \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -m 1777 /npm-cache
ENV npm_config_cache=/npm-cache \
    npm_config_update_notifier=false \
    npm_config_fund=false
