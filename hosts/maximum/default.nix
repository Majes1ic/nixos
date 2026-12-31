{
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix

    ../../modules/core

    ../../modules/hardware/nvidia.nix
    ../../modules/hardware/audio.nix
    ../../modules/hardware/networking.nix
    ../../modules/hardware/secure-boot.nix
    ../../modules/hardware/wheel.nix

    ../../modules/system/firewall.nix
    #../../modules/system/gnome.nix
    ../../modules/system/hyprland.nix
    (lib.modules.importApply ../../modules/system/ssh.nix { desktop = true; })
    ../../modules/system/virtualisation.nix

    ../../modules/programs/audio.nix
    ../../modules/programs/calendar-client.nix
    ../../modules/programs/steam.nix
    ../../modules/programs/vpn-browser.nix

    ../../modules/services/llama.nix
    #../../modules/services/sunshine.nix
  ];

  custom.virtualisation.graphicalVM = true;

  # RTX 3080 (10 GB). Building for this card only is much quicker.
  services.ollama = {
    package = pkgs.ollama-cuda.override { cudaArches = [ "sm_86" ]; };
    loadModels = [ "qwen3.5:9b" ];
  };

  environment.systemPackages = with pkgs; [
    lm_sensors
    code-cursor
  ];

  # WIREGUARD #
  networking.wg-quick.interfaces = {
    wg-discord = {
      address = [ "10.0.0.6/24" ];
      autostart = true;
      privateKeyFile = "/home/${username}/.wireguard/private";
      peers = [
        {
          publicKey = "PbFraM0QgSnR1h+mGwqeAl6e7zrwGuNBdAmxbnSxtms=";
          presharedKeyFile = "/etc/wireguard/discord-presharedKeyFile.txt";
          allowedIPs = [ "10.0.0.0/24" ];
          endpoint = "he908z488kp.sn.mynetname.net:13232";
          persistentKeepalive = 25;
        }
      ];
    };

    # No wg-home here: maximum is always on the home LAN, and being on the
    # tunnel too made replies to VPN clients (e.g. the probook) leave the
    # wrong way. VPN clients reach it at 192.168.88.251 via the router, like
    # homelab.

    wg-air = {
      configFile = "/etc/wireguard/AirVPN_Swiss_Maximum.conf";
      autostart = false;
    };
  };

  # The endpoint is a hostname, so starting fails if DNS isn't up yet at boot.
  systemd.services.wg-quick-wg-discord.serviceConfig = {
    Restart = "on-failure";
    RestartSec = 30;
  };

  networking.firewall = {
    # allowedUDPPorts = [ 51820 ];
    interfaces.wg-air.allowedTCPPorts = [ 36780 ];
    interfaces.wg-air.allowedUDPPorts = [ 36780 ];
    # Llama Chat, only for Caddy on the homelab
    extraCommands = "iptables -A nixos-fw -p tcp -s 192.168.88.253 --dport 11111 -j nixos-fw-accept";
  };

  programs.zsh.shellAliases = {
    wg-discord-up = "sudo systemctl start wg-quick-wg-discord";
    wg-discord-down = "sudo systemctl stop wg-quick-wg-discord";
    wg-air-up = "sudo systemctl start wg-quick-wg-air";
    wg-air-down = "sudo systemctl stop wg-quick-wg-air";
  };

  networking.hostId = "150ce5b1";
  networking.firewall.defaultInterfaces = [ "enp3s0" ];
  system.stateVersion = "23.05";

  #temp beamMP
  #security.pki.certificateFiles = [
  #  (pkgs.stdenvNoCC.mkDerivation {
  #    name = "beammp-cert";
  #    nativeBuildInputs = [ pkgs.curl ];
  #    builder = pkgs.writeScript "beammp-cert-builder" "curl -w %{certs} https://auth.beammp.com/userlogin -k > $out";
  #    outputHash = "sha256-IjPAWvD57XCoCqJ7cq5/Jr2w4Y17iFW7ws6/xMpDLBU=";
  #  })
  #];
}
