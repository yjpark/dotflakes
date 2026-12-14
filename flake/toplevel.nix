# Top-level flake glue
{ ... }: {
  perSystem =
    { pkgs
    , ...
    }: {
      formatter = pkgs.nixpkgs-fmt;

      # Packs imported by path from another flake (e.g. a `flake = false` input)
      # cannot resolve `flake.inputs.self`; they must use relative paths.
      checks.packs-shareable =
        let
          # Repo-relative files under packs/ still allowed to use inputs.self.
          allowlist = [ ];
        in
        pkgs.runCommand "packs-shareable" { } ''
          allowlist=" ${pkgs.lib.concatStringsSep " " allowlist} "
          failed=0
          while IFS= read -r file; do
            rel="packs/''${file##*/packs/}"
            case "$allowlist" in
              *" $rel "*) continue ;;
            esac
            if grep -n "inputs\.self" "$file"; then
              echo "error: $rel uses inputs.self; use a relative path so other flakes can import packs by path" >&2
              failed=1
            fi
          done < <(find ${../packs} -type f -name '*.nix' | sort)
          touch $out
          test "$failed" -eq 0
        '';

      checks.diag-grants =
        pkgs.runCommand "diag-grants-tests"
          {
            nativeBuildInputs = [ pkgs.bash pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.jq ];
          }
          ''
            DIAG_GRANTS_SCRIPTS=${../mixins/nixos/services/diag-grants} \
              bash ${../tests/diag-grants.sh}
            touch $out
          '';
    };
}
