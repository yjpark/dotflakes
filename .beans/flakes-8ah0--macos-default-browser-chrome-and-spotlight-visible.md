---
# flakes-8ah0
title: 'macOS: default browser Chrome and Spotlight-visible Home Manager apps'
status: completed
type: task
priority: normal
created_at: 2026-12-13T04:03:41Z
updated_at: 2026-12-13T04:09:04Z
---

Enable targets.darwin.copyApps (disable linkApps) so Home Manager .app bundles are copied into ~/Applications/Home Manager Apps for Spotlight, and add an idempotent defaultbrowser activation hook for Chrome on sora and mbp.

## Summary of Changes

- Added packs/home/gui/darwin/ (wired in packs/home/gui/default.nix):
  - copy-apps.nix: enables targets.darwin.copyApps and disables linkApps so Home Manager .app bundles are copied into ~/Applications/Home Manager Apps as real directories. Verified via mdfind on both sora and mbp that Spotlight indexes Antigravity.app and Google Chrome.app there.
  - default-browser.nix: idempotent activation hook running pkgs.defaultbrowser chrome after installPackages + copyApps. Verified '* chrome' on mbp (macOS 15). On sora (macOS 27), Apple ignores LSSetDefaultHandlerForURLScheme for the browser scheme without interactive user confirmation in System Settings > Desktop & Dock > Default web browser.
- Deployed via diag SSH (commits 822f2e5 and 45c5f16).
