# Home dashboard. Devices, accounts, the home location and dashboards are set up
# in the web UI and live in configDir (backed up below), so nothing private ends
# up in this public repo.
{
  config,
  lib,
  pkgs,
  ...
}:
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

  # Needed by mcp_server. Its tests stop on a warning from newer pytest-asyncio
  # versions unless this option is set.
  nixpkgs.overlays = [
    (_final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (_pyFinal: pyPrev: {
          aiohttp-sse = pyPrev.aiohttp-sse.overridePythonAttrs (old: {
            pytestFlags = (old.pytestFlags or [ ]) ++ [
              "--override-ini=asyncio_default_fixture_loop_scope=function"
            ];
          });
        })
      ];
    })
  ];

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
      "holiday" # UK bank holidays
      "mcp_server" # lets Claude Code look up devices
      "wyoming" # Piper and Whisper, below
    ];

    # Cards for the Home board dashboard
    customLovelaceModules = with pkgs.home-assistant-custom-lovelace-modules; [
      atomic-calendar-revive
      kiosk-mode
      mini-media-player
    ];

    config = {
      default_config = { };

      # Discovery does not work here, so Home Assistant would lose the speakers at
      # every restart. The file has `media_player: { hosts: <ip>,<ip> }`.
      sonos = "!include ${config.age.secrets.homeAssistantSonos.path}";

      # Used by the Home board dashboard, or pick it under Profile > Theme
      frontend.themes."Home board" = {
        primary-color = "#7dd3fc";
        accent-color = "#fbbf24";
        primary-text-color = "#f1f5f9";
        secondary-text-color = "#a8b5c8";
        primary-background-color = "#0f172a";
        secondary-background-color = "#1e293b";
        card-background-color = "#1e293b";
        divider-color = "rgba(255, 255, 255, 0.08)";
        lovelace-background = "linear-gradient(135deg, #0f172a 0%, #1e2a4a 50%, #3b2a55 100%) fixed";
        ha-card-background = "rgba(255, 255, 255, 0.07)";
        ha-card-border-color = "rgba(255, 255, 255, 0.10)";
        ha-card-border-radius = "20px";
        ha-card-box-shadow = "0 8px 24px rgba(0, 0, 0, 0.25)";
        # Text boxes
        input-fill-color = "rgba(255, 255, 255, 0.06)";
        input-ink-color = "#f1f5f9";
        input-label-ink-color = "#a8b5c8";
        mdc-text-field-fill-color = "rgba(255, 255, 255, 0.06)";
        ha-color-form-background = "rgba(255, 255, 255, 0.06)";
        ha-color-form-background-hover = "rgba(255, 255, 255, 0.10)";
      };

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

  # Text to speech that stays on this machine. Add it in the web UI: Wyoming
  # Protocol, host 127.0.0.1, port 10200. The voice is downloaded at first start.
  services.wyoming.piper.servers.home = lib.mkIf cfg.enable {
    enable = true;
    uri = "tcp://127.0.0.1:10200";
    voice = "en_GB-alba-medium";
    zeroconf.enable = false;
  };

  # Speech to text, also only on this machine. Add it the same way, with port
  # 10300. The host sets the model, and the package for its graphics card.
  services.wyoming.faster-whisper.servers.home = lib.mkIf cfg.enable {
    enable = true;
    uri = "tcp://127.0.0.1:10300";
    language = "en";
    zeroconf.enable = false;
  };

  age.secrets.homeAssistantSonos = lib.mkIf cfg.enable {
    file = ../../secrets/homeAssistantSonos.age;
    owner = "hass";
    group = "hass";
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
