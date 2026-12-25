{
  services.bentopdf = {
    enable = true;
    domain = "pdf.494203.xyz";
    caddy.enable = true;
  };

  # The module above adds the site itself; this adds our TLS and access rules
  custom.services.caddy.virtualHosts."pdf.494203.xyz" = {
    friends = true;
    extraConfig = "";
  };
}
