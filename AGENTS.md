# AGENTS.md

Rules for changing this repository, for maintainers and AI coding agents.
What it is and how to build: README.md.

- **This repository and its images are public.** Never commit or bake in a
  token, password, key, `.env` file or anything from a private project. No
  Dockerfile copies files from the build machine (`COPY`/`ADD` of local
  files), and no `ARG` or `ENV` carries a secret.
- Images are published only by `./build.sh publish`, from a clean `main` that
  matches GitHub, never from CI and never with `docker push` by hand.
- Every `FROM` is pinned by tag and digest, and an image is taken only 7 days
  after it was created (the Image cooldown check). A Gitleaks, Trivy or OSV-Scanner
  image update also updates its `*_VERSION` argument.
- A failing check is fixed, not silenced: accept a vulnerability in
  `.trivyignore.yaml` only when no fix can be used yet, with the reason and an
  expiry date.
- Only actions published by GitHub (`actions/*`, `github/*`), pinned to a full
  commit SHA with the version as a comment. Workflows keep
  `permissions: contents: read`, `persist-credentials: false` and a
  `timeout-minutes` on every job; CI gets no secrets.
- `main` changes only through pull requests with a Conventional Commit title
  (`feat:`, `fix:`, `chore:`, `ci:`, `docs:`), after CI passes.
- Formatting follows `.editorconfig` (4 spaces, 2 in YAML); English is US
  English.
