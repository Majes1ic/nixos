{
  services.trilium-server = {
    enable = true;
    port = 7901;
  };

  custom.backups.trilium = {
    paths = [ "/var/lib/trilium" ];
    exclude = [ "/var/lib/trilium/log" ];
    stopServices = [ "trilium-server.service" ];
    restore.pathOwnership."/var/lib/trilium" = {
      user = "trilium";
      group = "trilium";
    };
  };

  custom.services.caddy.virtualHosts."notes2.494203.xyz".extraConfig = ''
    reverse_proxy localhost:7901
  '';
}
