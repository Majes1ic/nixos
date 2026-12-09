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

    ../../modules/hardware/audio.nix
    ../../modules/hardware/networking.nix
    # Enable AFTER the first boot (lanzaboote needs keys created with sbctl first)
    # ../../modules/hardware/secure-boot.nix

    ../../modules/system/firewall.nix
    ../../modules/system/hyprland.nix
    (lib.modules.importApply ../../modules/system/ssh.nix { desktop = true; })
    ../../modules/system/virtualisation.nix

    ../../modules/programs/audio.nix
  ];

  custom.virtualisation.graphicalVM = true;

  # Plain systemd-boot for the first install. secure-boot.nix should take over
  # from this once enabled (mkDefault lets it override cleanly).
  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  # Hardware
  hardware.enableRedistributableFirmware = true; # Wi-Fi, Bluetooth, audio firmware
  hardware.bluetooth.enable = true;
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      vpl-gpu-rt
    ];
  };

  # Laptop power / thermals / housekeeping
  services.thermald.enable = true;
  services.power-profiles-daemon.enable = true; # don't enable alongside tlp
  services.upower.enable = true;
  services.fstrim.enable = true;
  services.fwupd.enable = true;
  zramSwap.enable = true;

  environment.systemPackages = with pkgs; [
    lm_sensors
    brightnessctl
  ];

  # Let brightnessctl write the backlight without sudo (udev rule + video group)
  services.udev.packages = [ pkgs.brightnessctl ];
  users.users.${username}.extraGroups = [ "video" ];

  # wg-home: the router is the hub of 10.0.1.0/24; only that subnet and the
  # home LAN go through the tunnel. The router needs a peer with this laptop's
  # public key and allowed-address 10.0.1.11/32.
  networking.wg-quick.interfaces.wg-home = {
    address = [ "10.0.1.11/24" ];
    autostart = true;
    privateKeyFile = "/home/${username}/.wireguard/private";
    peers = [
      {
        publicKey = "RZu9z1llyyWIb/Bn4oxde299W1J0ZUIrGY5HZX2OgFI=";
        allowedIPs = [
          "10.0.1.0/24"
          "192.168.88.0/24" # home LAN
        ];
        endpoint = "hh90a7hr8zt.sn.mynetname.net:51820";
        # Keeps the tunnel open through NAT on other networks
        persistentKeepalive = 25;
      }
    ];
    # Split DNS: only *.lan and *.494203.xyz (homelab services, which the
    # router resolves to LAN addresses) go to the router; everything else keeps
    # using the current network's DNS, so a stalled tunnel can't break all
    # lookups (or the re-resolving of the router's DDNS name).
    postUp = ''
      ${pkgs.systemd}/bin/resolvectl dns wg-home 10.0.1.1
      ${pkgs.systemd}/bin/resolvectl domain wg-home '~lan' '~494203.xyz'
      ${pkgs.systemd}/bin/resolvectl default-route wg-home false
    '';
  };
  # At boot Wi-Fi often isn't up yet, so the endpoint can't be resolved; keep
  # retrying instead of staying down
  systemd.services.wg-quick-wg-home.serviceConfig = {
    Restart = "on-failure";
    RestartSec = 30;
  };

  programs.zsh.shellAliases = {
    wg-home-up = "sudo systemctl start wg-quick-wg-home";
    wg-home-down = "sudo systemctl stop wg-quick-wg-home";
  };

  # No networking.hostId needed: that's only required for ZFS.
  # No networking.hostName either, assuming modules/core sets it from the
  # `hostname` specialArg like it does for maximum.

  system.stateVersion = "26.05"; # match `nixos-version` on the installer if it differs
}
