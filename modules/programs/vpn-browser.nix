# Firefox in its own network namespace, whose only way out is an AirVPN
# WireGuard tunnel. Nothing else on the system uses the tunnel. It starts with
# the browser rather than at boot, and stays up until vpn-browser-down.
{
  inputs,
  lib,
  pkgs,
  config,
  username,
  ...
}:
let
  vpn-firefox = pkgs.writeShellScriptBin "vpn-firefox" ''
    set -e
    ${config.systemd.package}/bin/systemctl start vpn.service
    profile="$HOME/.local/share/vpn-firefox"
    mkdir -p "$profile"
    exec ${config.security.wrapperDir}/vpntunnel vpn \
      ${pkgs.firefox}/bin/firefox --no-remote --profile "$profile" --name vpn-firefox "$@"
  '';
in
{
  imports = [ inputs.vpn-confinement.nixosModules.default ];

  programs.vpntunnel.enable = true;

  vpnNamespaces.vpn = {
    enable = true;
    # Needs its own AirVPN device: sharing wg-air's key would make the two conflict
    wireguardConfigFile = "/etc/wireguard/AirVPN_Browser.conf";
  };

  # Don't start at boot. vpn.service pulls in vpn-tunnel.service.
  systemd.services.vpn.wantedBy = lib.mkForce [ ];

  # Let the launcher start and stop this one unit without a password
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          action.lookup("unit") == "vpn.service" &&
          ["start", "stop"].indexOf(action.lookup("verb")) >= 0 &&
          subject.user == "${username}") {
        return polkit.Result.YES;
      }
    });
  '';

  programs.zsh.shellAliases = {
    vpn-browser-up = "systemctl start vpn.service";
    vpn-browser-down = "systemctl stop vpn.service";
  };

  environment.systemPackages = [
    vpn-firefox
    (pkgs.makeDesktopItem {
      name = "vpn-firefox";
      desktopName = "Firefox (VPN)";
      exec = "vpn-firefox %U";
      icon = "firefox";
      categories = [ "Network" ];
    })
  ];
}
