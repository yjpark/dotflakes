---
# flakes-tfd0
title: Bump kudo to b9e8acd and auto-discover kudo skills in container packs
status: completed
type: task
priority: normal
created_at: 2026-12-13T14:59:35Z
updated_at: 2026-12-13T15:05:24Z
---

From puppet controller prompt #3: bump kudo flake input to b9e8acd (adds /kudo-puppet-prompt and multi-target kudo-shim) and update kudoSkills in packs/home/container/programs/claude/skills/default.nix and packs/home/container/ai/antigravity.nix to auto-discover skills from kudo's .claude/skills directory instead of a hardcoded list.

## Summary of Changes

- Bumped kudo flake input from 787fed1 to b9e8acd (adds /kudo-puppet-prompt and multi-target kudo-shim).
- Replaced hardcoded kudoSkills lists in packs/home/container/programs/claude/skills/default.nix and packs/home/container/ai/antigravity.nix with auto-discovery via builtins.readDir on kudo's .claude/skills directory.
- Verified homeConfigurations.yj@yolo evaluates all 7 kudo skills (including kudo-puppet-prompt and kudo-design) for both .claude/skills and .gemini/config/skills; packs-shareable check passes.
