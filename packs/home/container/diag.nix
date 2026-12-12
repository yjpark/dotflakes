{ ... }:
# `diag <host>` from an agent container: ssh to a mesh host as yjpark using the
# shared diagnosis key that yolo-diag-key-push installs at ~/.ssh/yolo_diag.
# Access is grant-gated on the target: it only works while YJ has run
# `sudo diag-grant allow <this-host> ...` there (see mixins/nixos/services/
# diag-grants, design bean flakes-uo8k). Status/runbook: kudo `host-diag`.
{
  programs.fish.functions.diag = {
    description = "ssh to a mesh host as yjpark with the grant-gated shared diagnosis key";
    body = ''
      set -l target $argv[1]
      if not string match -q '*.*' -- $target
        set target $target.yjpark.headscale
      end
      ssh -i ~/.ssh/yolo_diag -o IdentitiesOnly=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new yjpark@$target $argv[2..-1]
    '';
  };
  programs.fish.completions.diag = ''
    complete -c diag -f -a "hub edger a13 p2 mbp sora" -d "headscale mesh host"
  '';
}
