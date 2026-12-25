{
  # Enable the File Browser service
  services.filebrowser = {
    enable = true;
    user = "filebrowser";
    group = "filebrowser";
    openFirewall = false; # We're proxying via Caddy

    settings = {
      root = "/data/srv/caddyfileserver";
      port = 8099;
    };
  };

  # Ensure the directory exists and is writable
  systemd.tmpfiles.rules = [
    "d /data/srv/caddyfileserver 0755 filebrowser filebrowser -"
    "d /var/cache/filebrowser 0755 filebrowser filebrowser -"
  ];

  custom.backups.filebrowser = {
    paths = [
      "/var/lib/filebrowser"
      "/data/srv/caddyfileserver"
    ];
    stopServices = [ "filebrowser.service" ];
    restore.pathOwnership = {
      "/var/lib/filebrowser" = {
        user = "filebrowser";
        group = "filebrowser";
      };
      "/data/srv/caddyfileserver" = {
        user = "filebrowser";
        group = "filebrowser";
      };
    };
  };

  custom.services.caddy.virtualHosts."files.494203.xyz" = {
    friends = true;
    extraConfig = ''
      reverse_proxy http://localhost:8099
    '';
  };
}
