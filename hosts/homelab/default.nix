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

    ../../modules/hardware/nvidia1060.nix
    ../../modules/hardware/networking.nix

    ../../modules/system/firewall.nix
    ../../modules/system/virtualisation.nix
    (lib.modules.importApply ../../modules/system/ssh.nix { desktop = false; })

    ../../modules/services/backups.nix
    ../../modules/services/caddy.nix
    ../../modules/services/jellyfin.nix
    ../../modules/services/immich.nix
    ../../modules/services/qbittorrent-nox.nix
    ../../modules/services/air-vpn.nix
    ../../modules/services/file-server.nix
    ../../modules/services/calibre.nix
    #../../modules/services/coop_minesweeper.nix
    #../../modules/services/mumble-server.nix
    ../../modules/services/monitoring.nix
    ../../modules/services/unifi.nix
    ../../modules/services/binary_cache.nix
    #../../modules/services/minecraftserver.nix
    ../../modules/services/valheim.nix
    ../../modules/services/uptime-kuma.nix
    ../../modules/services/torrent-stack.nix
    #../../modules/services/matrix-tuwunel.nix
    ../../modules/services/home-assistant.nix
    ../../modules/services/calendar.nix
    ../../modules/services/ntfy.nix
    ../../modules/services/claude-prompts.nix
    ../../modules/services/pdf.nix
    ../../modules/services/music.nix
    #../../modules/services/matrix.nix
    #../../modules/services/teamspeak3.nix
    #../../modules/services/dashy.nix
  ];

  # Llama Chat, which runs on maximum, so it only works while that PC is on
  custom.services.caddy.virtualHosts."llm.494203.xyz".extraConfig = ''
    reverse_proxy 192.168.88.251:11111
  '';

  # Whisper on the GTX 1060. The normal package has no CUDA support, and CUDA 12 is
  # the last version that supports this card. compute_61 lets newer cards run it
  # too, to test it on maximum.
  services.wyoming.faster-whisper = {
    package =
      let
        ctranslate2-cpp =
          (pkgs.ctranslate2.override {
            withCUDA = true;
            withCuDNN = false; # no longer supports the GTX 1060, and is optional
            cudaPackages = pkgs.cudaPackages_12;
          }).overrideAttrs
            (old: {
              cmakeFlags = builtins.filter (flag: !lib.hasInfix "CUDA_NVCC_FLAGS" flag) old.cmakeFlags ++ [
                (lib.cmakeFeature "CUDA_NVCC_FLAGS" "-gencode=arch=compute_61,code=sm_61;-gencode=arch=compute_61,code=compute_61")
              ];
            });
      in
      pkgs.wyoming-faster-whisper.override {
        python3Packages = pkgs.python3Packages.overrideScope (
          _: prev: { ctranslate2 = prev.ctranslate2.override { inherit ctranslate2-cpp; }; }
        );
      };
    servers.home = {
      device = "cuda";
      model = "small.en";
      # The default, float16, needs a newer card
      extraArgs = [
        "--compute-type"
        "int8_float32"
      ];
    };
  };

  custom.services.backups = {
    server.enable = true;
    # Template: enable once secrets/resticRemoteRepository.age (the friend's
    # repo URL) exists.
    remoteCopy.enable = false;
    # Uptime Kuma "Homelab backups" push monitor (heartbeat interval 26h)
    uptimeKumaPushUrl = "https://status.494203.xyz/api/push/x00l00PIRx5Z5vZbXntpSuSXV8FO8DC8";
  };

  # VM definitions and networks; disk images are excluded
  custom.backups.libvirt = {
    paths = [ "/var/lib/libvirt" ];
    exclude = [ "/var/lib/libvirt/images" ];
  };

  # Secrets that live outside agenix and can't be regenerated. The host key is
  # also what decrypts every agenix secret on this machine. /var/lib/nixos has
  # the user/group IDs NixOS assigned, so files on the pool keep their owners
  # after a reinstall.
  custom.backups.host-keys = {
    paths = [
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
      "/etc/wireguard"
      "/home/${username}/.wireguard"
      "/var/lib/nixos"
    ];
    restore.removeExisting = false;
  };

  networking.hostId = "d48f462c";
  networking.firewall.defaultInterfaces = [ "enp34s0" ];
  system.stateVersion = "23.05";
}
