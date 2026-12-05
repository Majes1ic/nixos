# need to configure port forwarding
{
  username,
  config,
  ...
}:
let
  mediaDir = "/data/media";
  vpnNamespace = "air-vpn";
  ports = {
    seerr = 5055;
    bazarr = 6767;
    radarr = 7878;
    sonarr = 8989;
    prowlarr = 9696;
  };
in
{
  #request manager
  services.seerr = {
    enable = true;
  };
  systemd.services.seerr.serviceConfig.SupplementaryGroups = [ "media" ];
  custom.services.caddy.virtualHosts."jellyseerr.494203.xyz".extraConfig = ''
    reverse_proxy localhost:${toString ports.seerr}
  '';

  #collection manager
  services.radarr = {
    enable = true;
    openFirewall = true;
  };
  systemd.services.radarr.serviceConfig.SupplementaryGroups = [ "media" ];
  custom.services.caddy.virtualHosts."radarr.494203.xyz".extraConfig = ''
    reverse_proxy localhost:${toString ports.radarr}
  '';

  #torrent finder
  services.sonarr = {
    enable = true;
  };
  custom.services.caddy.virtualHosts."sonarr.494203.xyz".extraConfig = ''
    reverse_proxy localhost:${toString ports.sonarr}
  '';
  systemd.services.sonarr.serviceConfig.SupplementaryGroups = [ "media" ];

  #torrent manager
  services.prowlarr = {
    enable = true;
  };

  systemd.services.prowlarr = {
    serviceConfig.SupplementaryGroups = [ "media" ];
    vpnConfinement = {
      enable = true;
      inherit vpnNamespace;
    };
  };

  # open prowlarr port from vpn network namespace
  vpnNamespaces."air-vpn".portMappings = [
    {
      from = ports.prowlarr;
      to = ports.prowlarr;
    }
  ];

  custom.services.caddy.virtualHosts."prowlarr.494203.xyz".extraConfig = ''
    reverse_proxy ${config.vpnNamespaces."air-vpn".namespaceAddress}:${toString ports.prowlarr}
  '';

  #subtitle manager
  services.bazarr = {
    enable = true;
  };
  systemd.services.bazarr.serviceConfig.SupplementaryGroups = [ "media" ];
  custom.services.caddy.virtualHosts."bazarr.494203.xyz".extraConfig = ''
    reverse_proxy localhost:${toString ports.bazarr}
  '';

  # *arr configs are SQLite, so each service is stopped for its (seconds-long)
  # backup. Cached posters and logs are skipped. seerr and prowlarr are
  # DynamicUser services whose state is in /var/lib/private.
  custom.backups = {
    seerr = {
      paths = [ "/var/lib/private/jellyseerr" ];
      exclude = [
        "/var/lib/private/jellyseerr/config/logs"
        "/var/lib/private/jellyseerr/config/cache"
      ];
      stopServices = [ "seerr.service" ];
    };

    radarr = {
      paths = [ "/var/lib/radarr" ];
      exclude = [
        "/var/lib/radarr/.config/Radarr/MediaCover"
        "/var/lib/radarr/.config/Radarr/logs"
      ];
      stopServices = [ "radarr.service" ];
      restore.pathOwnership."/var/lib/radarr" = {
        user = "radarr";
        group = "radarr";
      };
    };

    sonarr = {
      paths = [ "/var/lib/sonarr" ];
      exclude = [
        "/var/lib/sonarr/.config/NzbDrone/MediaCover"
        "/var/lib/sonarr/.config/NzbDrone/logs"
      ];
      stopServices = [ "sonarr.service" ];
      restore.pathOwnership."/var/lib/sonarr" = {
        user = "sonarr";
        group = "sonarr";
      };
    };

    prowlarr = {
      paths = [ "/var/lib/private/prowlarr" ];
      exclude = [ "/var/lib/private/prowlarr/logs" ];
      stopServices = [ "prowlarr.service" ];
    };

    bazarr = {
      paths = [ "/var/lib/bazarr" ];
      exclude = [
        "/var/lib/bazarr/log"
        "/var/lib/bazarr/cache"
      ];
      stopServices = [ "bazarr.service" ];
      restore.pathOwnership."/var/lib/bazarr" = {
        user = "bazarr";
        group = "bazarr";
      };
    };
  };

  users.groups.media = { };
  users.users.${username}.extraGroups = [ "media" ];

  systemd.tmpfiles.rules = [
    "d ${mediaDir} 0770 root media - -"
    # Torrents are downloaded and seeded here. They are hardlinked by the
    # relevant arr service to a media dir.
    "d ${mediaDir}/torrents 0775 root media - -"
    "d ${mediaDir}/torrents/movies 0775 qbittorrent-nox qbittorrent-nox - -"
    "d ${mediaDir}/torrents/shows 0775 qbittorrent-nox qbittorrent-nox - -"
    "d ${mediaDir}/torrents/music 0775 qbittorrent-nox qbittorrent-nox - -"
    "d ${mediaDir}/movies 0775 root media - -"
    "d ${mediaDir}/shows 0775 root media - -"
    "d ${mediaDir}/books 0775 root media - -"
    "d ${mediaDir}/music 0775 root media - -"
  ];

  networking.firewall.interfaces."${vpnNamespace}-br".allowedTCPPorts = [
    ports.radarr
    ports.sonarr
  ];
}
