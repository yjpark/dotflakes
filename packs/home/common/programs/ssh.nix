{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*".ForwardAgent = true;
  };
}
