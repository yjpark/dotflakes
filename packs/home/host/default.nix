{ flake, lib, currentSystem, ... }: {
  imports = [
    ../common
    ./common
  ] ++ (lib.optionals (lib.hasSuffix "-linux" currentSystem)
    (flake.inputs.autowire.gatherImportsRecursively ./linux)
  );
}
