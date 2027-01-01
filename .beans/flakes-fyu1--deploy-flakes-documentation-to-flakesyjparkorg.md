---
# flakes-fyu1
title: Deploy flakes documentation to flakes.yjpark.org
status: todo
type: feature
created_at: 2026-12-31T15:58:39Z
updated_at: 2026-12-31T15:58:39Z
---

Publish the `.flakes` documentation (`nix build .#docs`, built via `mdbook` + `mdbook-beans` in `flake/docs.nix`) to `flakes.yjpark.org` so personal setup docs, runbooks, and Windows/macOS/NixOS bootstrap guides are browsable online.

## Context

- `www.yjpark.org` is currently just a skeleton; `flakes.yjpark.org` can host the `.flakes` docs separately.
- Static site build already exists via `flake/docs.nix` (`nix build .#docs` / `mise run docs-build`).
- `yjpark/dotflakes` is a public GitHub repo.

## Open questions (to discuss before implementing)

- **Hosting target:** GitHub Pages (via GitHub Actions on push to `main`), Cloudflare Pages, or self-hosted on `hub.yjpark.org`?
- **Content scope / privacy:** Confirm whether `.beans/` should be included in the public site (`flake/docs.nix` currently bundles `.beans/` via `mdbook-beans`) or whether any internal hostnames/IPs/beans should be filtered.
- **DNS / TLS:** CNAME / A record for `flakes.yjpark.org` in DNS provider.
