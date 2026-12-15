{ lib
, flake
, ...
}:
let
  dirs = lib.filter (n: n != "codex") (
    builtins.attrNames (
      lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.)
    )
  );

  # Skills that live in the kudo repo and are installed with kudo. Dogfooded
  # here before kudo ships them to other machines. Auto-discovered from the
  # kudo flake so new skills (e.g. kudo-puppet-prompt) need no list edit.
  kudoSkillsDir = flake.inputs.kudo + "/.claude/skills";
  presentKudoSkills = builtins.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir kudoSkillsDir)
  );

  # Codex gets only the harness-neutral ones: kudo-design and kudo-session-list
  # (MCP tools + `kudo-shim`) and kudo-puppet-exit; kudo-puppet-enter has a Codex
  # edition below; -drive stays Claude Code only for now.
  codexDirs = lib.filter (n: builtins.elem n [ "kudo-design" "kudo-session-list" "kudo-puppet-exit" ]) presentKudoSkills;

  link = target: srcRoot: name: {
    name = "${target}/${name}";
    value = {
      source = srcRoot + "/${name}";
      recursive = true;
    };
  };
in
{
  home.file = builtins.listToAttrs (
    (map (link ".claude/skills" ./.) dirs)
    ++ (map (link ".claude/skills" kudoSkillsDir) presentKudoSkills)
    ++ (map (link ".codex/skills" kudoSkillsDir) codexDirs)
  ) // {
    # Codex edition of puppet-enter: our SKILL.md overrides the harness-specific
    # parts and points at the upstream text (kept as upstream.md so it never drifts).
    ".codex/skills/kudo-puppet-enter/SKILL.md".source = ./codex/kudo-puppet-enter/SKILL.md;
    ".codex/skills/kudo-puppet-enter/upstream.md".source = kudoSkillsDir + "/kudo-puppet-enter/SKILL.md";
  };
}
