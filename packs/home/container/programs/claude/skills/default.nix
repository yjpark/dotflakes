{ lib
, flake
, ...
}:
let
  dirs = builtins.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.)
  );

  # Skills that live in the kudo repo and are installed with kudo. Dogfooded
  # here before kudo ships them to other machines. Auto-discovered from the
  # kudo flake so new skills (e.g. kudo-puppet-prompt) need no list edit.
  kudoSkillsDir = flake.inputs.kudo + "/.claude/skills";
  presentKudoSkills = builtins.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir kudoSkillsDir)
  );
in
{
  home.file = builtins.listToAttrs (
    (map
      (name: {
        name = ".claude/skills/${name}";
        value = {
          source = ./. + "/${name}";
          recursive = true;
        };
      })
      dirs)
    ++ (map
      (name: {
        name = ".claude/skills/${name}";
        value = {
          source = kudoSkillsDir + "/${name}";
          recursive = true;
        };
      })
      presentKudoSkills)
  );
}
