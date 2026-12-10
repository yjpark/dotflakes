{ config, flake, lib, pkgs, ... }:
# The `host-diag` kudo recipe on the pc/edger HOST nodes: agent containers ask
# their own host (via the kudo MCP) which mesh hosts currently grant them
# diagnosis access, and get the exact runbook for getting a grant.
#
# Informational only — the recipe reads status and prints the runbook; creating
# or revoking a grant stays `sudo diag-grant ...` in YJ's hands on the target.
#
# The recipe's argv must sit in the node's seed rules (declared jobs pass the
# governance gate too), so extraRules below and the manifest entry both derive
# from the same derivation.
let
  inherit (flake) inputs;

  scripts = inputs.autowire.gatherScriptPackages_bash pkgs (
    inputs.self + /mixins/nixos/services/diag-grants
  );
  host-diag-status = lib.findFirst (s: s.name == "host-diag-status")
    (throw "host-diag-status not gathered") scripts;
in
{
  home.packages = [ host-diag-status ];

  # Node manifest: manual entries are recipes — named commands any session on
  # any host can start by name (job_start with node_recipe).
  home.file.".local/state/kudo-node/moco-processes.styx".text = ''
    proc (
      {name host-diag, argv ("${host-diag-status}/bin/host-diag-status"), cwd "${
        config.home.homeDirectory
      }", about "list this host's agent-container diagnosis grants on all mesh hosts, with the grant runbook"}
    )
  '';

  services.kudo-node.extraRules = lib.mkIf config.services.kudo-node.enable ''
    allow (("${host-diag-status}/bin/host-diag-status"))
  '';
}
