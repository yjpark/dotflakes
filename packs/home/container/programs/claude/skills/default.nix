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

  # Codex gets the same skills as Claude Code. kudo-puppet-enter has a Codex
  # edition below, so it is linked explicitly instead.
  codexDirs = lib.filter (n: n != "kudo-puppet-enter") presentKudoSkills;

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
    ++ (map (link ".codex/skills" ./.) dirs)
    ++ (map (link ".claude/skills" kudoSkillsDir) presentKudoSkills)
    ++ (map (link ".codex/skills" kudoSkillsDir) codexDirs)
  ) // {
    # Codex edition of puppet-enter: our SKILL.md overrides the harness-specific
    # parts and points at the upstream text (kept as upstream.md so it never drifts).
    ".codex/skills/kudo-puppet-enter/SKILL.md".source = ./codex/kudo-puppet-enter/SKILL.md;
    ".codex/skills/kudo-puppet-enter/upstream.md".source = kudoSkillsDir + "/kudo-puppet-enter/SKILL.md";
  };
}
