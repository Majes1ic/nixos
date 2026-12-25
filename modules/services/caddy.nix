{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (lib) mkOption mapAttrs types;
  cfg = config.custom.services.caddy;

  # The homelab itself, the home LAN and wg-home
  homeNetworks = [
    "127.0.0.0/8"
    "::1"
    "192.168.88.0/24"
    "10.4.4.0/24"
  ];
  # wg-discord
  friendNetworks = [ "10.0.0.0/24" ];
in
{
  options.custom.services.caddy = {
    virtualHosts = mkOption {
      type = types.attrs;
      default = { };
      description = ''
        Wrapper for Caddy virtual host config that configures DNS ACME for each
        endpoint. Only home networks can connect, unless `friends = true` also
        lets in wg-discord.
      '';
    };
  };

  config = {
    services.caddy = {
      enable = true;
      package = pkgs.caddy.withPlugins {
        plugins = [ "github.com/caddy-dns/porkbun@v0.3.1" ];
        hash = "sha256-HDHNqE+xe1gtBW38I5Lm/Hy5cYD4qOG4gMTIMOT2lvw=";
      };
      virtualHosts = mapAttrs (
        _: virtualHost:
        removeAttrs virtualHost [ "friends" ]
        // {
          extraConfig = ''
            tls {
              dns porkbun {
                api_key {env.PORKBUN_API_KEY}
                api_secret_key {env.PORKBUN_SECRET_API_KEY}
              }
              resolvers 1.1.1.1
            }
            handle_errors {
              respond 404
            }
            @outside not remote_ip ${
              toString (homeNetworks ++ lib.optionals (virtualHost.friends or false) friendNetworks)
            }
            respond @outside "Access denied" 403 {
              close
            }
            ${virtualHost.extraConfig}
          '';
        }
      ) cfg.virtualHosts;
    };

    custom.services.caddy.virtualHosts."*.494203.xyz".extraConfig = ''
      handle {
        respond "404 Not Found" 404
      }
    '';

    age.secrets.porkbunVars.file = ../../secrets/porkbunVars.age;
    systemd.services.caddy.serviceConfig.EnvironmentFile = config.age.secrets.porkbunVars.path;

    virtualisation.vmVariant = {
      services.caddy = {
        # Confusingly auto_https off doesn't actually server all hosts of http
        # Each virtualhost needs to explicity specify http://
        # https://caddy.community/t/making-sense-of-auto-https-and-why-disabling-it-still-serves-https-instead-of-http/9761
        globalConfig = lib.mkVMOverride ''
          debug
          auto_https off
        '';

        virtualHosts = lib.mkVMOverride (
          lib.mapAttrs (
            _: value: value // { hostName = ("http://" + value.hostName); }
          ) config.services.caddy.virtualHosts
        );
      };
    };
    networking.firewall.allowedUDPPorts = [ 443 ];
    networking.firewall.allowedTCPPorts = [
      443
      80
    ];

    # open ports on friends wg interface
    networking.firewall.interfaces."wg-discord".allowedUDPPorts = [ 443 ];
    networking.firewall.interfaces."wg-discord".allowedTCPPorts = [
      443
      80
    ];
  };
}
