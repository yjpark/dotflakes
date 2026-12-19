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
      if test (count $argv) -eq 0 -o "$argv[1]" = "list"
        set -l confs ~/.ssh/config.d/*.conf
        if test (count $confs) -eq 0
          echo "No active diag grants in ~/.ssh/config.d/"
          return 0
        end
        for f in $confs
          set -l name (basename $f .conf)
          set -l hosts (awk '/^Host / { sub(/^Host /, ""); print }' $f)
          set -l hname (awk '/^[[:space:]]*HostName / { print $2 }' $f)
          set -l port (awk '/^[[:space:]]*Port / { print $2 }' $f)
          if test -n "$port"
            printf '%-18s %s -> %s:%s\n' "$name" "$hosts" "$hname" "$port"
          else
            printf '%-18s %s -> %s\n' "$name" "$hosts" "$hname"
          end
        end
        return 0
      end
      set -l target $argv[1]
      # If target matches a grant in ~/.ssh/config.d/*.conf (e.g. edger, diag-22220, 100.127.0.5),
      # let ssh use its per-grant key and HostKeyAlias directly.
      if grep -qE "^Host (.* )?$target( |\$)" ~/.ssh/config.d/*.conf 2>/dev/null
        ssh -F ~/.ssh/config -o ConnectTimeout=8 $argv
        return $status
      end
      if not string match -q '*.*' -- $target
        set target $target.yjpark.headscale
      end
      ssh -F ~/.ssh/config -i ~/.ssh/yolo_diag -o IdentitiesOnly=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new yjpark@$target $argv[2..-1]
    '';
  };
  programs.fish.completions.diag = ''
    complete -c diag -f -a "list hub edger a13 p2 mbp sora pc g1" -d "headscale mesh host or list"
  '';
}
