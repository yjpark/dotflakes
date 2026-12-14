---
# flakes-9pl0
title: Unify starship themes into shared structure + colour palettes
status: completed
type: task
created_at: 2026-12-11T09:23:07Z
updated_at: 2026-12-11T09:23:07Z
---

Applied starship-themes.tar: shared segments/{header,format,modules,footer}.toml, palettes/{gruvbox-rainbow,tokyo-night,pastel-powerline}.toml, build-themes.sh replacing update-presets in mise.toml and justfile. Deleted old.toml and test.toml. Verified build-themes.sh is a no-op and yj@yolo home build contains the new themes.
