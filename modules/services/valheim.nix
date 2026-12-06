# Valheim dedicated server (Steam app 896660), installed and updated with
# steamcmd and run inside steam-run, which gives the Steam build the normal
# Linux file layout it expects.
#
#   /data/services/valheim/server   game files (re-downloadable, not backed up)
#   /data/services/valheim/saves    worlds, admin/ban lists (backed up)
#
# Lives in the `services` dataset (hosts/homelab/disko.nix). No password: the
# server isn't public and the firewall only lets in the LAN and wg-discord.
{
  lib,
  pkgs,
  ...
}:
let
  serverName = "Tom's Valheim";
  # Must match the world's file names (<worldName>.db / .fwl in saves/worlds_local)
  worldName = "Homelab";
  # Standby: only runs after `sudo systemctl start valheim`. Set true to start
  # it at boot (and on every deploy).
  autoStart = false;
  port = 2456; # uses UDP port and port + 1

  # Mods: unzip BepInExPack_Valheim (Thunderstore) into serverDir, put mod DLLs
  # in serverDir/BepInEx/plugins, then set this to true. Also turn autoUpdate
  # off, since game updates can break mods until their authors catch up.
  bepinex = false;
  autoUpdate = !bepinex;

  dataDir = "/data/services/valheim";
  serverDir = "${dataDir}/server";
  saveDir = "${dataDir}/saves";

  update = pkgs.writeShellScript "valheim-update" ''
    ${lib.getExe pkgs.steamcmd} +force_install_dir ${serverDir} \
      +login anonymous +app_update 896660 +quit
  '';

  # Runs inside steam-run, so LD_PRELOAD only reaches the server (not bwrap)
  launch = pkgs.writeShellScript "valheim-launch" ''
    set -eu
    cd ${serverDir}
    export SteamAppId=892970
    export LD_LIBRARY_PATH="./linux64''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    ${lib.optionalString bepinex ''
      # BepInEx doorstop (variable names for both doorstop 3 and 4)
      export DOORSTOP_ENABLED=1 DOORSTOP_ENABLE=TRUE
      export DOORSTOP_TARGET_ASSEMBLY=./BepInEx/core/BepInEx.Preloader.dll
      export DOORSTOP_INVOKE_DLL_PATH=./BepInEx/core/BepInEx.Preloader.dll
      export LD_LIBRARY_PATH="./doorstop_libs:$LD_LIBRARY_PATH"
      export LD_PRELOAD="libdoorstop_x64.so''${LD_PRELOAD:+:$LD_PRELOAD}"
    ''}
    exec ./valheim_server.x86_64 -nographics -batchmode \
      -name ${lib.escapeShellArg serverName} -world ${lib.escapeShellArg worldName} \
      -port ${toString port} -public 0 -savedir ${saveDir}
  '';
in
{
  users.groups.valheim = { };
  users.users.valheim = {
    isSystemUser = true;
    group = "valheim";
    home = dataDir; # steamcmd keeps its own files in ~/.steam
  };

  systemd.tmpfiles.rules = [
    "d ${dataDir} 0750 valheim valheim -"
    "d ${serverDir} 0750 valheim valheim -"
    "d ${saveDir} 0750 valheim valheim -"
  ];

  systemd.services.valheim = {
    description = "Valheim dedicated server";
    wantedBy = lib.optional autoStart "multi-user.target";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    unitConfig.RequiresMountsFor = [ dataDir ];
    environment.HOME = dataDir;
    serviceConfig = {
      User = "valheim";
      Group = "valheim";
      WorkingDirectory = serverDir;
      ExecStartPre = lib.mkIf autoUpdate "${update}";
      ExecStart = "${pkgs.steam-run}/bin/steam-run ${launch}";
      # The first start downloads ~1 GB
      TimeoutStartSec = "15min";
      # Valheim saves the world on SIGINT
      KillSignal = "SIGINT";
      TimeoutStopSec = "2min";
      Restart = "on-failure";
      RestartSec = 30;
    };
  };

  # LAN (enp34s0) and wg-discord. Friends over the internet would also need
  # UDP 2456-2457 forwarded on the router.
  networking.firewall.interfaces = lib.genAttrs [ "enp34s0" "wg-discord" ] (_: {
    allowedUDPPorts = [
      port
      (port + 1)
    ];
  });

  # Stopped during the backup so the world is saved and consistent. The game
  # files are skipped: steamcmd downloads them again.
  custom.backups.valheim = {
    paths = [ saveDir ] ++ lib.optional bepinex "${serverDir}/BepInEx/config";
    stopServices = [ "valheim.service" ];
    restore.pathOwnership.${dataDir} = {
      user = "valheim";
      group = "valheim";
    };
  };
}
