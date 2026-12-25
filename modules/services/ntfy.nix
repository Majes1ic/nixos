{ config, ... }:
{
  # NTFY_AUTH_USERS=<user>:<bcrypt>:user,...
  # NTFY_AUTH_TOKENS=<user>:<token>
  age.secrets.ntfyVars.file = ../../secrets/ntfyVars.age;

  # Push notifications to the ntfy phone app. Only reachable on the LAN and over
  # the VPNs, so the phone needs wg-home when it's away from home.
  services.ntfy-sh = {
    enable = true;
    environmentFile = config.age.secrets.ntfyVars.path;
    settings = {
      base-url = "https://ntfy.494203.xyz";
      listen-http = "127.0.0.1:2586";
      behind-proxy = true;
      # No access unless listed here
      auth-default-access = "deny-all";
      auth-access = [
        "tom:*:read-write"
        "todo-reminder:todo:write-only"
      ];
    };
  };

  custom.services.caddy.virtualHosts."ntfy.494203.xyz".extraConfig = ''
    reverse_proxy 127.0.0.1:2586
  '';
}
