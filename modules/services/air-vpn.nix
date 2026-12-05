{ inputs, ... }:
{
  imports = [ inputs.vpn-confinement.nixosModules.default ];

  vpnNamespaces.air-vpn = {
    enable = true;
    wireguardConfigFile = "/etc/wireguard/AirVPN_Netherlands_Homelab.conf";
    accessibleFrom = [ "127.0.0.1" ];
    namespaceAddress = "192.168.15.1";
  };

  # The AirVPN WireGuard config lives in /etc/wireguard, which is covered by
  # the host-keys backup in hosts/homelab/default.nix.
}
