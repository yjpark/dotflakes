# Authelia login gateway (auth.yjpark.org) and Caddy reverse proxy for the
# kudo console (kudo.yjpark.org -> edger over headscale).
{ config, ... }:
let
  instance = config.services.authelia.instances.main;
  stateDir = "/var/lib/authelia-main";
in
{
  sops.secrets."authelia/jwt_secret" = {
    sopsFile = ./secrets/authelia.yaml;
    key = "jwt_secret";
  };

  sops.secrets."authelia/session_secret" = {
    sopsFile = ./secrets/authelia.yaml;
    key = "session_secret";
  };

  sops.secrets."authelia/storage_encryption_key" = {
    sopsFile = ./secrets/authelia.yaml;
    key = "storage_encryption_key";
  };

  sops.secrets."authelia/users.yml" = {
    sopsFile = ./secrets/authelia-users.yaml;
    format = "yaml";
    key = "";
    owner = instance.user;
    group = instance.group;
    mode = "0400";
  };

  services.authelia.instances.main = {
    enable = true;

    secrets = {
      jwtSecretFile = config.sops.secrets."authelia/jwt_secret".path;
      sessionSecretFile = config.sops.secrets."authelia/session_secret".path;
      storageEncryptionKeyFile = config.sops.secrets."authelia/storage_encryption_key".path;
    };

    settings = {
      theme = "auto";
      default_2fa_method = "webauthn";

      server = {
        address = "tcp://127.0.0.1:9091/";
      };

      log = {
        level = "info";
      };

      webauthn = {
        disable = false;
        enable_passkey_login = true;
        # Experimental (Authelia 4.39): lets a user-verified passkey (Face ID /
        # fingerprint / PIN) satisfy `two_factor` without also prompting for password.
        experimental_enable_passkey_uv_two_factors = true;
        display_name = "yjpark.org";
        attestation_conveyance_preference = "indirect";
        selection_criteria = {
          discoverability = "preferred";
          user_verification = "preferred";
        };
      };

      authentication_backend = {
        password_reset.disable = true;
        file = {
          path = config.sops.secrets."authelia/users.yml".path;
          watch = false;
          password = {
            algorithm = "argon2";
          };
        };
      };

      session = {
        cookies = [
          {
            domain = "yjpark.org";
            authelia_url = "https://auth.yjpark.org";
            default_redirection_url = "https://kudo.yjpark.org";
            inactivity = "12h";
            expiration = "24h";
            remember_me = "1M";
          }
        ];
      };

      storage = {
        local = {
          path = "${stateDir}/db.sqlite3";
        };
      };

      notifier = {
        filesystem = {
          filename = "${stateDir}/notification.txt";
        };
      };

      access_control = {
        default_policy = "deny";
        rules = [
          {
            domain = "kudo.yjpark.org";
            policy = "two_factor";
          }
          {
            domain = "fleet.yjpark.org";
            policy = "two_factor";
          }
        ];
      };
    };
  };

  services.caddy.virtualHosts = {
    "auth.yjpark.org".extraConfig = ''
      reverse_proxy 127.0.0.1:9091
    '';

    # Route over headscale (WireGuard) to edger's incus-ingress Caddy, which
    # forwards yolo-8080.edger.yjpark.org -> 10.100.0.100:80 (Host: 8080.yolo.incus)
    # -> yolo's kudo-console on 127.0.0.1:8080.
    # flush_interval -1 avoids buffering 5s long-poll responses.
    "kudo.yjpark.org".extraConfig = ''
      forward_auth 127.0.0.1:9091 {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Email Remote-Name
      }
      reverse_proxy http://edger.yjpark.headscale:80 {
        header_up Host yolo-8080.edger.yjpark.org
        flush_interval -1
      }
    '';

    # The fleet console (hub-console) behind Authelia.
    "fleet.yjpark.org".extraConfig = ''
      forward_auth 127.0.0.1:9091 {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Email Remote-Name
      }
      reverse_proxy 127.0.0.1:8090 {
        flush_interval -1
      }
    '';
  };
}
