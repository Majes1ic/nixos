# This requires rlcraft server to be available to run in /var/lib/minecraft/rlcraft, and owned by minecraft:minecraft.

{ pkgs, ... }:

{
  users.groups.minecraft = { };
  users.users.minecraft = {
    isSystemUser = true;
    group = "minecraft";
    home = "/var/lib/minecraft";
  };

  systemd.services.minecraft-rlcraft = {
    #disabling for now as I am playing gregcraft
    enable = false;
    description = "RLCraft Minecraft Server";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      WorkingDirectory = "/data/services/minecraft/rlcraft";
      ExecStart = "${pkgs.jdk8_headless}/bin/java -Xms6G -Xmx14G -jar forge-1.12.2-14.23.5.2860.jar nogui";
      User = "minecraft";
      Restart = "on-failure";
    };
  };

  systemd.services.minecraft-gregtech = {
    enable = false;
    description = "Gregtech Minecraft Server";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      WorkingDirectory = "/data/services/minecraft/gregtech";
      ExecStart = "${pkgs.jdk25_headless}/bin/java -Xms6G -Xmx8G @java9args.txt -jar lwjgl3ify-forgePatches.jar nogui";
      User = "minecraft";
      Restart = "on-failure";
      MemoryHigh = "10G";
      MemoryMax = "12G";
    };
  };

  # Game server backup pattern: stop the server so the world is flushed and
  # consistent, back up, start it again (only if it was running). Each server
  # is its own job, so the downtime is just that server's backup.
  # For a server that must stay up, drop stopServices and use RCON instead:
  #   preBackupScript = ''
  #     ${pkgs.mcrcon}/bin/mcrcon -p "$(cat /run/agenix/rcon)" "save-off" "save-all flush"
  #     sleep 5
  #   '';
  #   postBackupScript = ''
  #     ${pkgs.mcrcon}/bin/mcrcon -p "$(cat /run/agenix/rcon)" "save-on"
  #   '';
  custom.backups.minecraft-gregtech = {
    paths = [ "/data/services/minecraft/gregtech" ];
    exclude = [
      "/data/services/minecraft/gregtech/logs"
      "/data/services/minecraft/gregtech/crash-reports"
    ];
    stopServices = [ "minecraft-gregtech.service" ];
    restore.pathOwnership."/data/services/minecraft/gregtech" = {
      user = "minecraft";
      group = "minecraft";
    };
  };

  # opening minecraft port for friends
  networking.firewall.interfaces."wg-discord".allowedTCPPorts = [ 25565 ];

  # below doesn't work as MC a TCP connection, which Caddy cannot handle
  #custom.services.caddy.virtualHosts."rlcraft.494203.xyz".extraConfig = ''
  #  reverse_proxy http://localhost:25565
  #'';
}
