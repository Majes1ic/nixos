# Home dashboard. Devices, accounts, the home location and dashboards are set up
# in the web UI and live in configDir (backed up below), so nothing private ends
# up in this public repo.
{ config, lib, ... }:
let
  cfg = config.services.home-assistant;
in
{
  custom.backups.home-assistant = lib.mkIf cfg.enable {
    paths = [ cfg.configDir ];
    stopServices = [ "home-assistant.service" ];
    restore.pathOwnership.${cfg.configDir} = {
      user = "hass";
      group = "hass";
    };
  };

  services.home-assistant = {
    enable = true;
    # Integrations that can be added in the web UI
    extraComponents = [
      # Components required to complete the onboarding
      "analytics"
      "google_translate"
      "met"
      "radio_browser"
      "shopping_list"
      # Recommended for fast zlib compression
      # https://www.home-assistant.io/integrations/isal
      "isal"

      "caldav" # Radicale
      "ntfy"
      "hue"
      "sonos"
      "webostv"
      "cast"
      "uptime_kuma"
      "jellyfin"
      "local_todo"
    ];
    config = {
      default_config = { };

      # Setting anything here would lock the name, location and units in the UI
      homeassistant.time_zone = null;

      # No `http` here: Home Assistant ignores it after the first start and keeps
      # its own copy, which it drops unless confirmed in the UI within 5 minutes.
      # The defaults work with the Caddy config below.

      # Let the UI manage these
      "automation ui" = "!include automations.yaml";
      "scene ui" = "!include scenes.yaml";
      "script ui" = "!include scripts.yaml";
    };
  };

  # The includes above have to exist
  systemd.tmpfiles.rules = lib.mkIf cfg.enable (
    map (file: "f ${cfg.configDir}/${file}.yaml 0600 hass hass") [
      "automations"
      "scenes"
      "scripts"
    ]
  );

  # Sonos speakers push their state to this port
  networking.firewall.allowedTCPPorts = lib.mkIf cfg.enable [ 1400 ];

  custom.services.caddy.virtualHosts."home.494203.xyz".extraConfig = ''
    reverse_proxy [::1]:8123 {
      # Home Assistant refuses this header unless its own settings trust Caddy
      header_up -X-Forwarded-For
    }
  '';
}
