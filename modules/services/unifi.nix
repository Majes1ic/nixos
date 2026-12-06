{ pkgs, ... }:
{
  services.unifi = {
    enable = true;
    openFirewall = true;
    unifiPackage = pkgs.unifi;
    mongodbPackage = pkgs.mongodb-7_0;
  };

  networking.firewall.interfaces."enp43s0".allowedTCPPorts = [ 8443 ];
  networking.firewall = {
    # https://help.ubnt.com/hc/en-us/articles/218506997
    allowedTCPPorts = [
      8080 # Device communication
      6789 # UniFi mobile speed test
    ];
    allowedUDPPorts = [
      10001 # Device discovery
    ];
  };

  # data/ holds everything: the embedded MongoDB, system.properties, the
  # keystore and UniFi's own autobackups. The other dirs in /var/lib/unifi are
  # empty mount points the NixOS module bind-mounts over at start. The
  # controller is stopped for a consistent copy (APs keep working meanwhile).
  custom.backups.unifi = {
    paths = [ "/var/lib/unifi/data" ];
    stopServices = [ "unifi.service" ];
    restore.pathOwnership."/var/lib/unifi/data" = {
      user = "unifi";
      group = "unifi";
    };
  };

  custom.services.caddy.virtualHosts."unifi.494203.xyz".extraConfig = ''
    reverse_proxy https://localhost:8443 {
      transport http {
        tls
        tls_insecure_skip_verify
      }

      # https://github.com/NixOS/nixpkgs/issues/498025
      header_up Host {hostport}
    }
  '';
}
