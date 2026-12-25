{
  services.memos = {
    enable = true;
  };

  custom.backups.memos = {
    paths = [ "/var/lib/memos" ];
    stopServices = [ "memos.service" ];
    restore.pathOwnership."/var/lib/memos" = {
      user = "memos";
      group = "memos";
    };
  };

  custom.services.caddy.virtualHosts."notes.494203.xyz".extraConfig = ''
    reverse_proxy http://localhost:5230
  '';
}
