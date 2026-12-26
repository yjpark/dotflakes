{ ... }:
# `diag <host>` from an agent container: ssh to a host granted by the parent
# host's `sudo diag-grant <user>@<host> 1h` or `sudo diag-grant self 1h`
# (see mixins/nixos/services/diag-grants). Status/runbook: kudo `host-diag`.
{
  programs.fish.functions.diag = {
    description = "ssh to a host with an active ephemeral diag-grant drop-in";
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
      if grep -qE "^Host (.* )?$target( |\$)" ~/.ssh/config.d/*.conf 2>/dev/null
        ssh -F ~/.ssh/config -o ConnectTimeout=8 $argv
        return $status
      end
      echo "No active diag grant for '$target' in ~/.ssh/config.d/" >&2
      echo "On the container's host, run:" >&2
      echo "  sudo diag-grant yjpark@$target 1h   (or: sudo diag-grant self 1h)" >&2
      return 1
    '';
  };
  programs.fish.completions.diag = ''
    complete -c diag -f -a "list self hub edger a13 p2 mbp sora pc g1" -d "granted host or list"
  '';
}
