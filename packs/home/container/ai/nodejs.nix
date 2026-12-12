{ pkgs
, ...
}: {
  home.packages = with pkgs; [
    pkgs.bun # needed by ccusage statusline
    pkgs.nodejs_24 # needed by ccline, agy-powerline
  ];
}
