{ flake, ... }: {
  imports = [
    (flake.inputs.self + /mixins/home/settings/kudo-node.nix)
    (flake.inputs.self + /mixins/home/settings/host-diag-recipe.nix)
  ];
}
