{ config, ... }:
{
  # `user:bcrypt` line. The user name must stay `tom`: calendars are stored
  # under /tom/, and each user only sees their own.
  age.secrets.radicaleHtpasswd = {
    file = ../../secrets/radicaleHtpasswd.age;
    owner = "radicale";
    group = "radicale";
  };

  services.radicale = {
    enable = true;
    settings = {
      server = {
        # Only reachable through Caddy
        hosts = [ "127.0.0.1:5232" ];
      };
      auth = {
        type = "htpasswd";
        htpasswd_filename = config.age.secrets.radicaleHtpasswd.path;
        htpasswd_encryption = "bcrypt";
      };
    };
  };

  # Plain files, safe to copy while running
  custom.backups.radicale = {
    paths = [ "/var/lib/radicale" ];
    restore.pathOwnership."/var/lib/radicale" = {
      user = "radicale";
      group = "radicale";
    };
  };

  custom.services.caddy.virtualHosts."calendar.494203.xyz" = {
    friends = true;
    extraConfig = ''
      reverse_proxy 127.0.0.1:5232
    '';
  };
}
