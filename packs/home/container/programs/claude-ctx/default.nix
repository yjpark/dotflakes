{ ... }:
let
  skills = [
    "ctx-auto"
    "ctx-keep"
    "ctx-sparse"
  ];
in
{
  home.file = {
    ".claude/scripts/ctx-guard.py".source = ./ctx-guard.py;
  } // builtins.listToAttrs (map
    (name: {
      name = ".claude/skills/${name}";
      value = {
        source = ./skills/${name};
        recursive = true;
      };
    })
    skills);
}
