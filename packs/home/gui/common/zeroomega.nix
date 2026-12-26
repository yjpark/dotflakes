{ ... }:
# Managed Proxy SwitchyOmega 3 (ZeroOmega) profile backup shared across all
# GUI hosts (macOS + Linux). Import via ZeroOmega -> Options -> Import/Export
# -> Restore from file -> ~/.config/zeroomega/ZeroOmegaOptions.bak.
{
  xdg.configFile."zeroomega/ZeroOmegaOptions.bak".source = ./ZeroOmegaOptions.bak;
}
