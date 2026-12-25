{
  services.jellyfin = {
    enable = true;
    openFirewall = true;
  };

  users.users.jellyfin = {
    extraGroups = [
      "media"
      "qbittorrent-nox"
    ];
  };

  systemd.services.jellyfin.serviceConfig.SupplementaryGroups = [
    "media"
    "qbittorrent-nox"
  ];

  # Config, users, watch history (data/jellyfin.db) and plugins. Artwork in
  # metadata/ is re-downloaded by a library scan, so it's skipped. Media lives
  # in /data/media and is not backed up. Cache is in /var/cache/jellyfin.
  custom.backups.jellyfin = {
    paths = [ "/var/lib/jellyfin" ];
    exclude = [
      "/var/lib/jellyfin/log"
      "/var/lib/jellyfin/transcodes"
      "/var/lib/jellyfin/metadata"
    ];
    stopServices = [ "jellyfin.service" ];
    restore.pathOwnership."/var/lib/jellyfin" = {
      user = "jellyfin";
      group = "jellyfin";
    };
  };

  custom.services.caddy.virtualHosts."jellyfin.494203.xyz" = {
    friends = true;
    extraConfig = ''
      reverse_proxy localhost:8096
    '';
  };
}
