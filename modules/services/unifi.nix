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

  # Includes the embedded MongoDB, so the controller is stopped for a
  # consistent copy (APs keep working while it's down).
  custom.backups.unifi = {
    paths = [ "/var/lib/unifi" ];
    exclude = [
      "/var/lib/unifi/logs"
      "/var/lib/unifi/run"
    ];
    stopServices = [ "unifi.service" ];
    restore.pathOwnership."/var/lib/unifi" = {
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
