{ flake, ... }: {
  imports = [
    ../common
  ] ++ (flake.inputs.autowire.gatherImportsRecursively ./.);

  kimiCode.defaultPermissionMode = "auto";
}
