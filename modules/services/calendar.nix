{ config, ... }:
{
  # `user:bcrypt` lines for `tom` and `claude`. The name `tom` must stay:
  # calendars are stored under /tom/. See `rights` for who sees what.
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
    rights = {
      # Everyone gets their own calendars and lists
      root = {
        user = ".+";
        collection = "";
        permissions = "R";
      };
      principal = {
        user = ".+";
        collection = "{user}";
        permissions = "RW";
      };
      collections = {
        user = ".+";
        collection = "{user}/[^/]+";
        permissions = "rw";
      };
      # Claude Code can also use my to-do list, but not my calendars. The `d`
      # stops it from deleting the whole list.
      claude-todo = {
        user = "claude";
        collection = "tom/todo";
        permissions = "rwd";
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
