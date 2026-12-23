{ lib
, flake
, pkgs
, config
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
  # edition below, so it is selected explicitly instead. (Kimi Code also reads
  # ~/.agents/skills as a fallback, so packs/home/common/kudo-mcp.nix links
  # upstream kudo skills into ~/.kimi-code/skills where Kimi checks first.)
  codexDirs = lib.filter (n: n != "kudo-puppet-enter") presentKudoSkills;

  codexSkillNames = lib.unique (dirs ++ codexDirs ++ [ "kudo-puppet-enter" ]);
  retiredCodexSkillNames = [
    "brainstorming-skill"
    "ctx-auto"
    "ctx-keep"
    "ctx-sparse"
    "internalize"
    "start-night-shift"
    "tinker-plan"
    "wander-chat"
  ];

  # Codex ignores SKILL.md files that are symlinks, so assemble a real tree and
  # have activation copy it into ~/.agents/skills (the user-skill directory Codex
  # scans) instead of linking it through home-manager.
  codexSkillsTree = pkgs.runCommand "codex-skills" { } (
    ''
      mkdir -p $out
    ''
    + lib.concatMapStringsSep "\n" (name: ''
      cp -rL ${./. + "/${name}"} $out/${name}
    '') dirs
    + lib.concatMapStringsSep "\n" (name: ''
      cp -rL ${kudoSkillsDir + "/${name}"} $out/${name}
    '') codexDirs
    + ''
      mkdir -p $out/kudo-puppet-enter
      cp -L ${./codex/kudo-puppet-enter/SKILL.md} $out/kudo-puppet-enter/SKILL.md
      cp -L ${kudoSkillsDir}/kudo-puppet-enter/SKILL.md $out/kudo-puppet-enter/upstream.md
    ''
  );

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
  );

  home.activation.codexSkillsStage = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    ''
      _codex_skills="${config.home.homeDirectory}/.agents/skills"
      run ${pkgs.coreutils}/bin/mkdir -p "$_codex_skills"
    ''
    + lib.concatMapStringsSep "\n" (name: ''
      run ${pkgs.coreutils}/bin/rm -rf "$_codex_skills/${name}"
    '') retiredCodexSkillNames
    + lib.concatMapStringsSep "\n" (name: ''
      run ${pkgs.coreutils}/bin/rm -rf "$_codex_skills/${name}"
      run ${pkgs.coreutils}/bin/cp -rL --no-preserve=mode ${codexSkillsTree}/${name} "$_codex_skills/${name}"
    '') codexSkillNames
  );
}
