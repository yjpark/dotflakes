{ flake, ... }: {
  imports = [
    ../../common
  ] ++ (flake.inputs.autowire.gatherImportsRecursively ./.);
}
