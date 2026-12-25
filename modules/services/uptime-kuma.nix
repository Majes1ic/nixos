{
  services.uptime-kuma = {
    enable = true;
    #settings = {
    #  DATA_DIR = lib.mkForce "/data/services/uptimekuma/";
    #};
  };

  # DynamicUser service: the real directory is /var/lib/private/uptime-kuma
  # (/var/lib/uptime-kuma is a symlink) and systemd fixes ownership itself.
  custom.backups.uptime-kuma = {
    paths = [ "/var/lib/private/uptime-kuma" ];
    stopServices = [ "uptime-kuma.service" ];
  };

  custom.services.caddy.virtualHosts."status.494203.xyz" = {
    friends = true;
    extraConfig = ''
      reverse_proxy localhost:3001
    '';
  };
}
