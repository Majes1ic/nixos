# Music stack. slskd is the Soulseek client (confined to the AirVPN
# namespace): search and download albums in its web UI. beets then tags
# finished downloads against MusicBrainz and moves them into the library:
#
#   beet import /data/media/soulseek/downloads
#
# Navidrome and Jellyfin stream the library from ${mediaDir}/music, and slskd
# shares it back.
#
# Secrets: secrets/musicVars.age is slskd's env file:
#   SLSKD_SLSK_USERNAME=<soulseek account, created on first login>
#   SLSKD_SLSK_PASSWORD=<soulseek password>
#   SLSKD_USERNAME=<slskd web UI user>
#   SLSKD_PASSWORD=<slskd web UI password>
#   SLSKD_JWT_KEY=<random, e.g. openssl rand -hex 32; the default is public>
#   SLSKD_API_KEY=<random, optional; for API clients>
{
  config,
  lib,
  username,
  ...
}:
let
  mediaDir = "/data/media";
  soulseekDir = "${mediaDir}/soulseek";
  downloadsDir = "${soulseekDir}/downloads";
  incompleteDir = "${soulseekDir}/incomplete";

  vpnNamespace = "air-vpn";
  vpnAddress = config.vpnNamespaces.${vpnNamespace}.namespaceAddress;

  ports = {
    slskd = 5030;
    # public port for VPN, configured on the AirVPN site
    soulseek = 22829;
    navidrome = 4533;
  };
in
{
  age.secrets.musicVars.file = ../../secrets/musicVars.age;

  # Soulseek client
  services.slskd = {
    enable = true;
    domain = null;
    environmentFile = config.age.secrets.musicVars.path;
    settings = {
      soulseek.listen_port = ports.soulseek;
      directories = {
        downloads = downloadsDir;
        incomplete = incompleteDir;
      };
      # Sharing back is expected on Soulseek; many users won't upload to
      # people who share nothing. Mounted read-only by the module.
      shares = {
        directories = [ "${mediaDir}/music" ];
        # re-scan every 6h (minutes) so beets imports get shared
        cache.retention = 360;
      };
      # Lifespans in minutes; the defaults keep everything forever.
      retention = {
        # just the Downloads list in the web UI
        transfers.download = {
          succeeded = 1440; # 1 day
          errored = 4320; # 3 days, to spot and retry failures
          cancelled = 60;
        };
        # leftover partial files from failed/cancelled downloads
        files.incomplete = 10080; # 7 days
        # files.complete is deliberately unset: it would delete finished
        # downloads that haven't been imported with beets yet.
      };
    };
  };

  systemd.services.slskd = {
    serviceConfig = {
      SupplementaryGroups = [ "media" ];
      # beets (run as ${username}, in media) has to tag and move downloads
      UMask = "0002";
    };
    vpnConfinement = {
      enable = true;
      inherit vpnNamespace;
    };
  };

  vpnNamespaces.${vpnNamespace} = {
    portMappings = [
      {
        from = ports.slskd;
        to = ports.slskd;
      }
    ];
    vpn.allowedTCPPorts = [ ports.soulseek ];
    vpn.allowedUDPPorts = [ ports.soulseek ];
  };

  custom.services.caddy.virtualHosts."music.494203.xyz".extraConfig = ''
    reverse_proxy ${vpnAddress}:${toString ports.slskd}
  '';

  # Music streaming server (web UI + Subsonic API for apps)
  services.navidrome = {
    enable = true;
    settings = {
      Address = "127.0.0.1";
      Port = ports.navidrome;
      MusicFolder = "${mediaDir}/music";
    };
  };
  systemd.services.navidrome.serviceConfig.SupplementaryGroups = [ "media" ];
  # The module creates MusicFolder as navidrome:navidrome 0700 if missing;
  # it's owned by the media rule in torrent-stack.nix instead.
  systemd.tmpfiles.settings.navidromeDirs."${mediaDir}/music" = lib.mkForce { };
  custom.services.caddy.virtualHosts."navidrome.494203.xyz".extraConfig = ''
    reverse_proxy localhost:${toString ports.navidrome}
  '';

  # Tagger/organiser, run by hand: `beet import ${downloadsDir}`
  home-manager.users.${username}.programs.beets = {
    enable = true;
    settings = {
      directory = "${mediaDir}/music";
      # musicbrainz is a plugin since beets 2.4 and has to be listed
      plugins = [
        "musicbrainz"
        # second metadata source, no API key; better for new/small releases
        # and still gives candidates when MusicBrainz is overloaded (503s)
        "deezer"
        "fetchart"
        "embedart"
        "duplicates"
        "info"
        "edit"
        "permissions"
        "lyrics"
      ];
      # Fetched on import; `beet lyrics` backfills the library. Synced (LRC)
      # lyrics are embedded in the files, which Jellyfin/Finamp display.
      lyrics = {
        synced = true;
        # never replace synced lyrics with plain ones
        keep_synced = true;
        # Only the synced sources. Genius (plain text) is left out because
        # beets' shared built-in key is constantly rate limited (429s), and
        # Google needs an API key.
        sources = [
          "lrclib"
          "lrcmux"
        ];
      };
      # Each candidate costs a full release lookup at MusicBrainz' 1 req/s
      # limit; the right match is almost always in the top 3 (default 5).
      musicbrainz.search_limit = 3;
      import = {
        # Soulseek downloads aren't seeded, so take them out of downloads
        move = true;
        write = true;
        log = "~/.config/beets/import.log";
      };
      # Group-writable so slskd/Jellyfin (media) can read and it stays
      # manageable; setgid keeps new album dirs in the media group.
      permissions = {
        file = "664";
        dir = "2775";
      };
    };
  };

  systemd.tmpfiles.rules = [
    # setgid so everything below stays in the media group
    "d ${soulseekDir} 2775 root media - -"
    "d ${downloadsDir} 2775 slskd media - -"
    "d ${incompleteDir} 2775 slskd media - -"
  ];

  custom.backups = {
    slskd = {
      paths = [ "/var/lib/slskd" ];
      exclude = [ "/var/lib/slskd/logs" ];
      stopServices = [ "slskd.service" ];
      restore.pathOwnership."/var/lib/slskd" = {
        user = "slskd";
        group = "slskd";
      };
    };

    # users, playlists, play counts, stars (SQLite); artwork cache is rebuilt
    navidrome = {
      paths = [ "/var/lib/navidrome" ];
      exclude = [ "/var/lib/navidrome/cache" ];
      stopServices = [ "navidrome.service" ];
      restore.pathOwnership."/var/lib/navidrome" = {
        user = "navidrome";
        group = "navidrome";
      };
    };

    # beets library database (match history, MusicBrainz ids) and import log
    beets = {
      paths = [ "/home/${username}/.config/beets" ];
      restore.pathOwnership."/home/${username}/.config/beets" = {
        user = username;
        group = "users";
      };
    };
  };
}
