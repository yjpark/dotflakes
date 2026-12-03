{
  lib,
  flake,
  ...
}:
let
  dirs = builtins.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.)
  );

  # Skills that live in the kudo repo and are installed with kudo. Dogfooded
  # here before kudo ships them to other machines. Filtered by existence so an
  # older kudo pin (before a skill landed) still evaluates.
  kudoSkills = [
    "kudo-session-list"
    "kudo-puppet-enter"
    "kudo-puppet-exit"
    "kudo-puppet-drive"
    "kudo-puppet-release"
  ];
  presentKudoSkills = builtins.filter (
    name: builtins.pathExists (flake.inputs.kudo + "/.claude/skills/${name}")
  ) kudoSkills;
in
{
  home.file = builtins.listToAttrs (
    (map (name: {
      name = ".claude/skills/${name}";
      value = {
        source = ./. + "/${name}";
        recursive = true;
      };
    }) dirs)
    ++ (map (name: {
      name = ".claude/skills/${name}";
      value = {
        source = flake.inputs.kudo + "/.claude/skills/${name}";
        recursive = true;
      };
    }) presentKudoSkills)
  );
}
