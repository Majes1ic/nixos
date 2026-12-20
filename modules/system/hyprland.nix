{
  lib,
  pkgs,
  config,
  username,
  hostname,
  inputs,
  ...
}:
let
  inherit (config.custom.virtualisation) vmVariant;
  mod = if vmVariant then "ALT" else "SUPER";

  # The desktop is the only host with the three-monitor + Nvidia setup;
  # laptops (zbook, probook) get the plain internal-panel config.
  isDesktop = hostname == "maximum";

  # Nerd Font glyphs written as \uXXXX escapes so they survive copy/paste and
  # editors that strip private-use characters (Nix strings have no \u escape,
  # so go through JSON). Browse codepoints at https://www.nerdfonts.com/cheat-sheet
  icon = hex: builtins.fromJSON ''"\u${hex}"'';

  monitorsLua =
    if isDesktop then
      ''
        hl.monitor({ output = "HDMI-A-1", mode = "3840x2160@120", position = "1920x0", scale = 1 })
        hl.monitor({ output = "DP-2",     mode = "2560x1440@75",  position = "0x2160", scale = 1 })
        hl.monitor({ output = "DP-3",     mode = "2560x1440@360", position = "2560x2160", scale = 1 })
      ''
    else
      ''
        -- Internal laptop panel. Check the name with `hyprctl monitors`.
        -- Scale 1 matches the desktop look; try 1.25 / 1.5 if it's too small.
        hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1 })
      '';

  # hyprlock: empty = render on every monitor (DP-3 only exists on the desktop)
  lockMonitor = if isDesktop then "DP-3" else "";

  # With the Lua config, `hyprctl dispatch` takes a Lua dispatcher expression;
  # the old `hyprctl dispatch dpms off` form errors out and does nothing.
  dpmsOff = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
  dpmsOn = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";

  # Halve the current brightness (saving it for `brightnessctl -r`). A fixed
  # target like 10% would brighten the screen when it's already set lower.
  dimScreen = pkgs.writeShellScript "dim-screen" ''
    b=${lib.getExe pkgs.brightnessctl}
    cur=$($b get)
    half=$((cur / 2))
    $b -s set $((half > 0 ? half : 1))
  '';

  # Play/pause media on a four-finger tap. Hyprland can only bind swipes and
  # pinches, and libinput reports nothing at all for a quick multi-finger tap,
  # so read the touchpad's raw evdev events: the kernel holds BTN_TOOL_QUADTAP
  # while four fingers are down. Four fingers down and up within 1s, moving
  # less than 5mm (the touchpad is 12 units/mm), is a tap; a four-finger swipe
  # is just as quick but travels further. (evtest's output is fully buffered
  # when piped, hence stdbuf.)
  fourFingerTap = pkgs.writeShellScript "four-finger-tap" ''
    dev=
    for d in /sys/class/input/event*; do
      if grep -qi touchpad "$d/device/name" 2>/dev/null; then
        dev=/dev/input/''${d##*/}
        break
      fi
    done
    [ -n "$dev" ] || { echo "no touchpad found" >&2; exit 1; }

    ${lib.getExe' pkgs.coreutils "stdbuf"} -oL ${lib.getExe pkgs.evtest} "$dev" \
    | ${lib.getExe pkgs.gawk} '
        {
          if (!match($0, /^Event: time ([0-9.]+), .*\(([A-Z_]+)\), value (-?[0-9]+)/, m)) next
          t = m[1]; code = m[2]; v = m[3] + 0
        }
        code == "ABS_X" { x = v }
        code == "ABS_Y" { y = v }
        quad && (code == "ABS_X" || code == "ABS_Y") {
          d = (x - x0) ^ 2 + (y - y0) ^ 2
          if (d > maxd) maxd = d
        }
        code == "BTN_TOOL_QUADTAP" && v == 1 { quad = 1; t0 = t; x0 = x; y0 = y; maxd = 0 }
        code == "BTN_TOOL_QUADTAP" && v == 0 && quad {
          quad = 0
          if (t - t0 < 1.0 && maxd < 60 ^ 2)
            system("${lib.getExe pkgs.playerctl} play-pause")
        }
      '
  '';

  # Launcher power entries: ask in a small fuzzel menu first, with Cancel
  # selected, so a stray Enter in the launcher can't reboot/power off
  powerAction = pkgs.writeShellScript "power-action" ''
    case "$1" in
      reboot) label="Reboot" ;;
      poweroff) label="Shut down" ;;
      *) exit 1 ;;
    esac
    choice=$(printf 'Cancel\n%s\n' "$label" \
      | ${lib.getExe pkgs.fuzzel} --dmenu --lines 2 --prompt "$label? ")
    [ "$choice" = "$label" ] && exec systemctl "$1"
  '';

  # Succeeds when no charger is connected. Checks every mains/USB supply
  # rather than a fixed name, since that differs between laptops (AC, ADP1...).
  onBattery = pkgs.writeShellScript "on-battery" ''
    for s in /sys/class/power_supply/*; do
      case "$(cat "$s/type")" in
        Mains|USB) [ "$(cat "$s/online" 2>/dev/null)" = 1 ] && exit 1 ;;
      esac
    done
    exit 0
  '';
in
{
  # use package from hyprland flake
  #  nixpkgs.overlays = lib.singleton (
  #    final: _: {
  #      hyprland = inputs.hyprland.packages.${pkgs.system}.hyprland;
  #      xdg-desktop-portal-hyprland =
  #        inputs.hyprland.packages.${pkgs.system}.xdg-desktop-portal-hyprland.override
  #          {
  #            inherit (final) hyprland;
  #          };
  #    }
  #  );

  # hyprland binary cache
  nix.settings = {
    substituters = [ "https://hyprland.cachix.org" ];
    trusted-public-keys = [ "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=" ];
  };

  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  security.pam.services.hyprlock = { };

  # managed with home-manager
  xdg.portal.enable = lib.mkForce false;

  # polkit-agent
  systemd.packages = [ pkgs.hyprpolkitagent ];
  systemd.user.services.hyprpolkitagent = {
    path = lib.mkForce [ ];
    serviceConfig.Slice = "background-graphical.slice";
    wantedBy = [ "graphical-session.target" ];
  };

  # notifies if user services fail
  systemd.user.services.fumon = {
    enable = true;
    wantedBy = [ "graphical-session.target" ];
    path = lib.mkForce [ ];
    serviceConfig.ExecStart = [
      "" # to replace original ExecStart
      (lib.getExe' pkgs.uwsm "fumon")
    ];
  };

  # The four-finger-tap service reads the touchpad, which needs the input group
  users.users.${username}.extraGroups = lib.mkIf (!isDesktop) [ "input" ];

  # automatically populate with primary user whilst still prompting for password
  services.getty = {
    autologinUser = "tom";
    #loginOptions = username;
    #extraArgs = [ "--skip-login" ];
  };

  # Disable timeout as with --skip-login the default timeout of 60 seconds
  # causes it to repeatedly timeout indefinitely
  security.loginDefs.settings.LOGIN_TIMEOUT = 0;

  # If not ssh and uwsm is allowed to start, launch hyprland.desktop with uwsm
  environment.loginShellInit = lib.mkOrder 2000 ''
    if test -z $SSH_TTY && uwsm check may-start -q; then
      exec uwsm start ${pkgs.hyprland}/share/wayland-sessions/hyprland.desktop >/dev/null
    fi

    # ensure home-manager variables have precedence over system variables
    . "/etc/profiles/per-user/${username}/etc/profile.d/hm-session-vars.sh"
  '';

  # Necessary for xdg-portal home-manager module to work with useUserPackages enabled
  # https://github.com/nix-community/home-manager/pull/5184
  # NOTE: When https://github.com/nix-community/home-manager/pull/2548 gets
  # merged this may no longer be needed
  environment.pathsToLink = [
    "/share/xdg-desktop-portal"
    "/share/applications"
  ];

  home-manager.users.${username} = {
    wayland.windowManager.hyprland = {
      enable = true;
      systemd.enable = false; # we use uwsm instead
      package = null;
      portalPackage = null;

      # Hyprland >= 0.55 replaced hyprlang with Lua (hyprland.lua instead of
      # hyprland.conf). hyprlang still works for a couple more releases, but
      # new features only land in Lua from here on.
      # https://hypr.land/news/26_lua/
      configType = "lua";

      # NOTE: I've deliberately NOT used the `settings` attrset here.
      # home-manager's Nix-attrset -> Lua serializer is still shaking out bugs
      # around exactly the stuff this config relies on (`$mod`-style strings,
      # comma-separated positional values) — see
      # https://github.com/nix-community/home-manager/issues/9468 — so instead
      # this is hand-written Lua, appended verbatim via extraConfig.
      #
      # A handful of dispatcher/effect names below are my best inference from
      # the wiki rather than a confirmed example (flagged inline with VERIFY).
      # Run `home-manager switch`, then `hyprctl reload`, and watch for
      # Hyprland's red error popup — it reports bad dispatcher args at
      # runtime rather than failing silently.
      extraConfig = ''
        local mod = "${mod}"
        local modShift = mod .. " + SHIFT"
        local modShiftCtrl = mod .. " + SHIFT + CTRL"

        ------------------
        ---- MONITORS ----
        ------------------
        ${monitorsLua}

        -------------------
        ---- AUTOSTART ----
        -------------------
        -- exec-once has no direct keyword anymore; hook the session-start event.
        -- https://wiki.hypr.land/Configuring/Basics/Autostart/
        hl.on("hyprland.start", function()
            hl.exec_cmd("${lib.getExe pkgs.xrandr} --output DP-3 --primary")
        end)

        -----------------------
        ---- LOOK AND FEEL ----
        -----------------------
        hl.config({
            input = {
                accel_profile = "flat",
                -- Held keys (e.g. backspace) start repeating sooner and faster
                -- (defaults: 600ms delay, 25/s)
                repeat_delay = 300,
                repeat_rate = 50,
                touchpad = {
                    natural_scroll = true, -- content follows fingers, like a phone
                },
            },
            -- VERIFY: assuming "cursor" still nests under hl.config() the same
            -- way it did as a top-level hyprlang category.
            cursor = {
                enable_hyprcursor = false,
            },
            -- Shorter workspace swipes: a full swipe is 100px of finger travel
            -- (default 300) and 20% of it is enough to switch (default 50%)
            gestures = {
                workspace_swipe_distance = 100,
                workspace_swipe_cancel_ratio = 0.2,
            },
            general = {
                border_size = 2,
                gaps_out = 10,
                resize_on_border = true,
            },
            decoration = {
                rounding = 10,
                blur = {
                    enabled = true,
                    special = true,
                    size = 2,
                    passes = 3,
                },
            },
            animations = {
                enabled = true,
            },
        })

        -- Four-finger swipe left/right moves between workspaces
        hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })

        -- Bezier curves (same control points as before, re-expressed as point pairs)
        hl.curve("easeInOutQuart", { type = "bezier", points = { {0.76, 0}, {0.24, 1} } })
        hl.curve("fluentDecel",    { type = "bezier", points = { {0, 0.2}, {0.4, 1} } })
        hl.curve("easeOutCirc",    { type = "bezier", points = { {0, 0.55}, {0.45, 1} } })
        hl.curve("easeOutCubic",   { type = "bezier", points = { {0.33, 1}, {0.68, 1} } })
        hl.curve("easeinoutsine",  { type = "bezier", points = { {0.37, 0}, {0.63, 1} } })
        hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })

        -- VERIFY leaf names ("fadeSwitch"/"fadeDim"/"specialWorkspace") against
        -- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
        hl.animation({ leaf = "windowsIn",        enabled = true,  speed = 3,   bezier = "easeOutCubic", style = "popin 30%" })
        hl.animation({ leaf = "windowsOut",       enabled = true,  speed = 3,   bezier = "fluentDecel",  style = "popin 70%" })
        hl.animation({ leaf = "windowsMove",      enabled = true,  speed = 4,   bezier = "easeOutQuint" })
        hl.animation({ leaf = "fadeIn",           enabled = true,  speed = 3,   bezier = "easeOutCubic" })
        hl.animation({ leaf = "fadeOut",          enabled = true,  speed = 1.7, bezier = "easeOutCubic" })
        hl.animation({ leaf = "fadeSwitch",       enabled = false, speed = 1,   bezier = "easeOutCirc" })
        hl.animation({ leaf = "fadeDim",          enabled = true,  speed = 4,   bezier = "fluentDecel" })
        hl.animation({ leaf = "workspaces",       enabled = true,  speed = 3,   bezier = "easeOutCubic", style = "slide" })
        hl.animation({ leaf = "specialWorkspace", enabled = true,  speed = 3,   bezier = "easeOutCubic", style = "slidevert" })
        hl.animation({ leaf = "layers",           enabled = true,  speed = 4,   bezier = "easeOutQuint" })

        --------------------------------
        ---- WORKSPACES / WINDOWRULES --
        --------------------------------
        hl.workspace_rule({ workspace = "special:social", gaps_in = 20, gaps_out = 40 })
        hl.workspace_rule({ workspace = "name:game", monitor = "DP-3" })

        hl.window_rule({ match = { class = "discord" }, workspace = "special:social silent" })
        hl.window_rule({ match = { class = "mumble" },  workspace = "special:social silent" })
        -- desktop entry's StartupWMClass is app.fluxer.FluxerDesktop
        hl.window_rule({ match = { class = ".*[Ff]luxer.*" }, workspace = "special:social silent" })

        -- VERIFY: old rule matched `content 3`; not confirmed whether the Lua
        -- match table wants the number 3 or a string like "game" here.
        hl.window_rule({
            match = { content = 3 },
            workspace = "name:game silent",
            center = true,
            fullscreen = true,
        })
        hl.window_rule({
            match = { class = "^(steam_app_.*|hl_linux|hl2_linux)$" },
            workspace = "name:game silent",
            center = true,
            fullscreen = true,
        })

        ---------------------
        ---- KEYBINDINGS ----
        ---------------------
        hl.bind(mod .. " + H", hl.dsp.focus({ direction = "left" }))
        hl.bind(mod .. " + L", hl.dsp.focus({ direction = "right" }))
        hl.bind(mod .. " + K", hl.dsp.focus({ direction = "up" }))
        hl.bind(mod .. " + J", hl.dsp.focus({ direction = "down" }))

        hl.bind(modShift .. " + J", hl.dsp.focus({ workspace = "m-1" }))
        hl.bind(modShift .. " + K", hl.dsp.focus({ workspace = "m+1" }))
        hl.bind(mod .. " + mouse:275", hl.dsp.focus({ workspace = "m-1" }))
        hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e-1" }))
        hl.bind(mod .. " + mouse:276", hl.dsp.focus({ workspace = "m+1" }))
        hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e+1" }))

        -- VERIFY: no documented example for swap-with-neighbour; assuming it's
        -- the same window.move() dispatcher with `direction` instead of `workspace`.
        hl.bind(mod .. " + left",  hl.dsp.window.move({ direction = "left" }))
        hl.bind(mod .. " + right", hl.dsp.window.move({ direction = "right" }))
        hl.bind(mod .. " + up",    hl.dsp.window.move({ direction = "up" }))
        hl.bind(mod .. " + down",  hl.dsp.window.move({ direction = "down" }))
        hl.bind(modShift .. " + left",  hl.dsp.window.move({ workspace = "r-1" }))
        hl.bind(modShift .. " + right", hl.dsp.window.move({ workspace = "r+1" }))

        hl.bind(mod .. " + W", hl.dsp.window.close())
        hl.bind(mod .. " + C", hl.dsp.window.float({ action = "toggle" }))

        -- VERIFY: old `fullscreen, 1` = maximize, `fullscreen, 0` = real fullscreen.
        -- Argument name/values for hl.dsp.window.fullscreen() not confirmed.
        hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ mode = "maximized" }))
        hl.bind(modShift .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

        hl.bind(mod .. " + CTRL + L", hl.dsp.exec_cmd("loginctl lock-session"))

        hl.bind(modShiftCtrl .. " + Q", hl.dsp.exec_cmd("loginctl terminate-session \"$XDG_SESSION_ID\""))

        -- VERIFY: no documented example for relative monitor focus.
        hl.bind(mod .. " + TAB", hl.dsp.focus({ monitor = "+1" }))

        hl.bind(mod .. " + Return", hl.dsp.exec_cmd("uwsm app Alacritty.desktop"))
        hl.bind(modShift .. " + Return", hl.dsp.focus({ workspace = "emptym" }))
        hl.bind(modShift .. " + Return", hl.dsp.exec_cmd("uwsm app Alacritty.desktop"))

        hl.bind(mod .. " + Space", hl.dsp.exec_cmd("uwsm app firefox.desktop"))
        hl.bind(modShift .. " + Space", hl.dsp.focus({ workspace = "emptym" }))
        hl.bind(modShift .. " + Space", hl.dsp.exec_cmd("uwsm app firefox.desktop"))

        hl.bind(mod .. " + D", hl.dsp.workspace.toggle_special("social"))
        -- ...and start Fluxer if it isn't running (the rule above puts it in
        -- social). No-op on hosts without Fluxer installed. The process is
        -- electron, so match on the asar path; [s] keeps the pattern from
        -- matching this sh -c itself.
        hl.bind(mod .. " + D", hl.dsp.exec_cmd("command -v fluxer >/dev/null && ! pgrep -f [s]hare/fluxer/app.asar >/dev/null && uwsm app app.fluxer.FluxerDesktop.desktop"))
        -- VERIFY: "silent" as a window.move() option field is inferred from the
        -- old `movetoworkspacesilent` dispatcher name, not a confirmed field.
        hl.bind(modShift .. " + D", hl.dsp.window.move({ workspace = "special:social", silent = true }))

        hl.bind(modShift .. " + S", hl.dsp.exec_cmd("hyprscreenshot --notify"))

        hl.bind(mod .. " + G", hl.dsp.focus({ workspace = "name:game" }))
        hl.bind(modShift .. " + G", hl.dsp.window.move({ workspace = "name:game" }))

        -- Workspace switching / moving windows to a workspace, mod+[0-9] and
        -- mod+shift(+ctrl)+[0-9]. A plain Lua loop replaces the lib.genList
        -- trick this used to need at the Nix level.
        for i = 0, 9 do
            local key = tostring(i)
            local ws = tostring(i == 0 and 10 or i)
            hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = ws }))
            hl.bind(modShift .. " + " .. key, hl.dsp.window.move({ workspace = ws }))
            hl.bind(modShiftCtrl .. " + " .. key, hl.dsp.window.move({ workspace = ws, silent = true })) -- VERIFY silent field
        end

        -- Tap-Super-alone to open/close fuzzel (old `bindr`)
        hl.bind(mod .. " + " .. mod .. "_L", hl.dsp.exec_cmd("pkill fuzzel || fuzzel"), { release = true })

        -- Move/resize windows by dragging (old `bindm`)
        hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
        hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

        --------------------------------
        ---- VOLUME / BRIGHTNESS KEYS --
        --------------------------------
        -- VERIFY: `locked` (works on lockscreen) and `repeating` (hold to repeat)
        -- are assumed to be the Lua names of the old bindl / bindel flags.
        local wpctl = "${lib.getExe' pkgs.wireplumber "wpctl"}"
        local brightnessctl = "${lib.getExe pkgs.brightnessctl}"
        local held = { locked = true, repeating = true }

        hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(wpctl .. " set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), held)
        hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(wpctl .. " set-volume @DEFAULT_AUDIO_SINK@ 5%-"), held)
        hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(wpctl .. " set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
        hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(wpctl .. " set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })

        -- -e4 = perceptual curve, -n2 = never go fully black
        hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(brightnessctl .. " -e4 -n2 set 5%+"), held)
        hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(brightnessctl .. " -e4 -n2 set 5%-"), held)
      '';
    };

    services.hypridle = {
      enable = true;
      settings = {
        general = {
          lock_cmd = "pidof hyprlock || hyprlock"; # avoid starting multiple hyprlock instances.
          before_sleep_cmd = "loginctl lock-session"; # lock before suspend.
          after_sleep_cmd = "${dpmsOn}"; # to avoid having to press a key twice to turn on the display.
        };

        listener =
          if isDesktop then
            [
              {
                timeout = 600; # 10min
                on-timeout = "loginctl lock-session"; # lock screen when timeout has passed
              }
              {
                timeout = 900; # 15min
                on-timeout = "${dpmsOff}"; # screen off when timeout has passed
                on-resume = "${dpmsOn}"; # screen on when activity is detected after timeout has fired.
              }
              {
                timeout = 1800; # 30min
                on-timeout = "systemctl suspend"; # suspend pc
              }
            ]
          else
            [
              {
                timeout = 240; # 4min
                on-timeout = "${dimScreen}"; # dim as a warning before locking
                on-resume = "brightnessctl -r"; # restore previous brightness
              }
              {
                timeout = 300; # 5min
                on-timeout = "loginctl lock-session";
              }
              {
                timeout = 330; # 5.5min
                on-timeout = "${dpmsOff}";
                on-resume = "${dpmsOn} && brightnessctl -r";
              }
              {
                timeout = 900; # 15min, only on battery so plugged-in downloads/ssh keep running
                on-timeout = "${onBattery} && systemctl suspend";
              }
            ];
      };
    };

    # Setting env vars for Nvidia as per wiki. Set in uwsm/env conf as this is recommended
    # (desktop only: the laptops are Intel-only, and these break GLX + VA-API there)
    xdg.configFile."uwsm/env" = lib.mkIf isDesktop {
      text = ''
        export LIBVA_DRIVER_NAME=nvidia
        export __GLX_VENDOR_LIBRARY_NAME=nvidia
        export NVD_BACKEND=direct
      '';
    };

    # Portal acts as medium for interactions between hyprland and backend services
    xdg.portal = {
      enable = lib.mkForce true;
      xdgOpenUsePortal = true;
      extraPortals = with pkgs; [
        xdg-desktop-portal-hyprland
        xdg-desktop-portal-gtk
      ];
      configPackages = [ pkgs.hyprland ];
    };

    # Power options in the launcher. "restart" and "reboot" both find Reboot
    # (generic name + keywords); "shutdown"/"poweroff" find Shut Down.
    xdg.desktopEntries = {
      reboot = {
        name = "Reboot";
        genericName = "Restart";
        comment = "Restart the computer";
        exec = "${powerAction} reboot";
        icon = "system-reboot";
        categories = [ "System" ];
        settings.Keywords = "restart;reboot;";
      };
      shutdown = {
        name = "Shut Down";
        genericName = "Power Off";
        comment = "Turn the computer off";
        exec = "${powerAction} poweroff";
        icon = "system-shutdown";
        categories = [ "System" ];
        settings.Keywords = "shutdown;poweroff;power off;turn off;";
      };
    };

    programs.fuzzel = {
      enable = true;
      settings = {
        main = {
          launch-prefix = "uwsm app --";
          terminal = "alacritty";
          # also search Keywords=, so e.g. "restart" finds Reboot
          fields = "filename,name,generic,keywords";

          # Width of the launcher window
          width = 50; # This is a percentage of screen width
          # Number of entries to display
          lines = 15;

          # Horizontal padding inside the launcher window
          horizontal-pad = 20;
          # Vertical padding inside the launcher window
          vertical-pad = 10;

          # Font settings
          font = "monospace:size=12"; # Using monospace to match Waybar
          line-height = 20; # Gives some breathing room between entries
        };

        colors = {
          # Background of the launcher window with transparency
          background = "00000088"; # Pure black, fully opaque

          # Text color for entries
          text = "777777ff"; # Grey (fuzzel needs RRGGBBAA; 6 digits rejects the whole config)

          # Color of matching text when searching
          match = "ffffffff"; # Red to highlight matching characters

          # Selected entry background and text
          selection = "1a1a1aff"; # Dark gray for selected item background
          selection-text = "ffffffff"; # White text for selected item

          # Border color
          border = "666666ff"; # Gray border to match the theme
        };

        border = {
          # Border settings
          width = 2; # 2px border to match Dunst's frame width
          radius = 0; # Square corners to match Waybar and Dunst
        };
      };
    };

    programs.waybar = {
      enable = true;
      systemd.enable = true;
      # "bare-brackets": no bar background, just shadowed text over the
      # wallpaper; [ bracketed ] groups split by /, and the active workspace
      # as a solid inverted block
      style = ''
        * {
          border: none;
          border-radius: 0;
          font-family: "FiraCode Nerd Font Mono";
          font-size: 13px;
          font-weight: bold;
          min-height: 0;
        }

        window#waybar {
          background: transparent;
          color: #ffffff;
          /* heavy shadow instead of a background keeps it legible on any wallpaper */
          text-shadow: 0 0 3px rgba(0, 0, 0, 0.9), 0 1px 2px rgba(0, 0, 0, 0.9);
        }

        #workspaces { padding-left: 6px; }

        #workspaces button {
          color: rgba(255, 255, 255, 0.35);
          padding: 0 4px;
          min-width: 0;
        }

        #workspaces button:not(.empty) { color: rgba(255, 255, 255, 0.7); }

        #workspaces button.active {
          color: #000000;
          background: rgba(255, 255, 255, 0.9);
          text-shadow: none;
        }

        #workspaces button:hover {
          background: rgba(0, 0, 0, 0.3);
          box-shadow: none;
        }

        #window { padding: 0 6px; font-weight: normal; }
        window#waybar.empty #window { padding: 0; }

        #custom-open, #custom-close, #custom-sep { color: rgba(255, 255, 255, 0.5); }
        #custom-open  { padding: 0 4px 0 10px; }
        #custom-close { padding: 0 10px 0 4px; }
        #custom-sep   { padding: 0 2px; }

        #clock, #pulseaudio, #backlight, #cpu, #memory, #battery, #tray {
          padding: 0 5px;
        }

        #battery.warning:not(.charging)  { color: #ffcc00; }
        #battery.critical:not(.charging) { color: #ff3b3b; }
        #pulseaudio.muted { color: rgba(255, 255, 255, 0.45); }

        tooltip { background: rgba(0, 0, 0, 0.85); }
        tooltip label { color: #ffffff; text-shadow: none; }
      '';
      settings.bar = {
        layer = "top";
        height = 24;
        margin = "0 0 0 0";

        clock = {
          interval = 10;
          format = "{:%H:%M %a %d %b}";
        };

        "custom/open" = {
          format = "[";
          tooltip = false;
        };
        "custom/close" = {
          format = "]";
          tooltip = false;
        };
        "custom/sep" = {
          format = "/";
          tooltip = false;
        };

        cpu = {
          format = "${icon "f2db"} {usage}%";
        };

        memory = {
          format = "${icon "efc5"} {percentage}%";
        };

        pulseaudio = {
          format = "{icon} {volume}%";
          format-muted = "${icon "f026"} muted";
          format-icons.default = [
            (icon "f027")
            (icon "f028")
          ];
          scroll-step = 5;
          on-click = "pavucontrol";
        };

        # only shown on hosts that have a backlight / battery
        backlight = {
          format = "${icon "f185"} {percent}%";
          scroll-step = 5;
        };

        battery = {
          format = "{icon} {capacity}%";
          format-charging = "${icon "f0e7"} {capacity}%";
          format-icons = map icon [
            "f244"
            "f243"
            "f242"
            "f241"
            "f240"
          ];
          states = {
            warning = 30;
            critical = 15;
          };
        };

        tray = {
          spacing = 14;
          show-passive-items = true;
        };

        # Always show 1-9 on the laptop's single screen. Not on the desktop:
        # with three monitors every bar would claim all nine.
        "hyprland/workspaces" = lib.optionalAttrs (!isDesktop) {
          persistent-workspaces."*" = 9;
        };
        "hyprland/window" = {
          max-length = 60;
          separate-outputs = true;
        };

        modules-left = [
          "hyprland/workspaces"
          "custom/sep"
          "hyprland/window"
        ];
        modules-center = [
          "custom/open"
          "clock"
          "custom/close"
        ];
        # [ tray / pulseaudio / (backlight /) cpu / memory (/ battery) ]
        modules-right = [
          "custom/open"
        ]
        ++ lib.intersperse "custom/sep" (
          [
            "tray"
            "pulseaudio"
          ]
          ++ lib.optionals (!isDesktop) [ "backlight" ]
          ++ [
            "cpu"
            "memory"
          ]
          ++ lib.optionals (!isDesktop) [ "battery" ]
        )
        ++ [ "custom/close" ];
      };
    };

    systemd.user.services.four-finger-tap = lib.mkIf (!isDesktop) {
      Unit = {
        Description = "Play/pause media on a four-finger touchpad tap";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        Slice = "background-graphical.slice";
        ExecStart = fourFingerTap;
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    systemd.user.services.waybar = {
      Unit.After = lib.mkForce [ "graphical-session.target" ];
      Service.Slice = "app-graphical.slice";
    };

    services.dunst = {
      enable = true;
      settings = {
        # Global settings for notifications
        global = {
          # Display settings
          monitor = 1;
          follow = "none";
          width = 400;
          height = 300;
          origin = "top-right";
          offset = "20x50";
          scale = 0;
          notification_limit = 20;

          # Progress bar settings
          progress_bar = true;
          progress_bar_height = 10;
          progress_bar_frame_width = 1;
          progress_bar_min_width = 150;
          progress_bar_max_width = 300;

          # Theme settings that match your black theme
          frame_width = 2;
          frame_color = "#000000";
          separator_height = 10;
          separator_color = "#666666";
          padding = 12;
          horizontal_padding = 12;
          gap_size = 8;
          text_icon_padding = 0;

          # Font configuration
          font = "monospace 10";
          line_height = 0;
          markup = "full";
          format = "<b>%s</b>\n%b";
          alignment = "left";
          vertical_alignment = "center";

          # Appearance tweaks
          icon_position = "left";
          min_icon_size = 32;
          max_icon_size = 128;
          corner_radius = 0; # Square corners to match waybar

          # Behavior settings
          sort = true;
          idle_threshold = 120;
          show_age_threshold = 60;
        };

        # Styling for urgent notifications
        urgency_low = {
          background = "#000000";
          foreground = "#ffffff";
          timeout = 10;
        };

        urgency_normal = {
          background = "#000000";
          foreground = "#ffffff";
          timeout = 10;
        };

        urgency_critical = {
          background = "#000000";
          foreground = "#ff0000"; # Red text for critical notifications
          frame_color = "#ff0000"; # Red frame for critical notifications
          timeout = 0; # Don't auto-dismiss critical notifications
        };
      };
    };

    gtk = {
      enable = true;
      iconTheme = {
        name = "Papirus-Dark";
        package = pkgs.papirus-icon-theme;
      };
    };

    home.pointerCursor = {
      gtk.enable = true;
      name = "Bibata-Modern-Classic";
      package = pkgs.bibata-cursors;
      size = 24;
    };

    # Hyprpaper needs a config file otherwise it core dumps
    # hyprpaper >= 0.8 syntax: one wallpaper block per monitor, empty = all
    xdg.configFile."hypr/hyprpaper.conf".text = ''
      ipc = true
      splash = false

      wallpaper {
        monitor =
        path = /home/tom/Pictures/wallpaper-0.png
        fit_mode = cover
      }
    '';

    systemd.user.services.hyprpaper = {
      Unit = {
        Description = "Hyprpaper Wallpaper Daemon";
        PartOf = [ "graphical-session.target" ];
        Requires = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };

      Service = {
        Slice = "background-graphical.slice";
        ExecStart = lib.getExe pkgs.hyprpaper;
      };

      Install.WantedBy = [ "graphical-session.target" ];
    };

    # "clock-thin-soft": very large light-weight clock, small spaced-out date
    # and a hairline password box over the lightly blurred wallpaper
    xdg.configFile."hypr/hyprlock.conf".text = ''
      general {
        hide_cursor = true
      }

      background {
        monitor = ${lockMonitor}
        path = /home/${username}/Pictures/wallpaper-0.png
        blur_passes = 3
        blur_size = 7
        brightness = 0.55
      }

      label {
        monitor = ${lockMonitor}
        text = $TIME
        font_family = FiraCode Nerd Font Light
        font_size = 140
        color = rgba(255, 255, 255, 0.95)
        position = 0, 200
        halign = center
        valign = center
      }

      label {
        monitor = ${lockMonitor}
        text = cmd[update:60000] date +"%A  %-d  %B" | tr '[:lower:]' '[:upper:]'
        font_family = FiraCode Nerd Font Light
        font_size = 14
        color = rgba(255, 255, 255, 0.6)
        position = 0, 70
        halign = center
        valign = center
      }

      input-field {
        monitor = ${lockMonitor}
        size = 240, 36
        outline_thickness = 1
        rounding = 0
        outer_color = rgba(255, 255, 255, 0.35)
        inner_color = rgba(0, 0, 0, 0.0)
        font_color = rgb(255, 255, 255)
        check_color = rgba(255, 255, 255, 0.9)
        fail_color = rgb(255, 120, 120)
        fail_text = $FAIL
        dots_size = 0.15
        dots_spacing = 0.5
        fade_on_empty = true
        placeholder_text =
        position = 0, -30
        halign = center
        valign = center
      }
    '';

    home.packages = with pkgs; [
      inputs.hyprscreenshot.packages.${pkgs.stdenv.hostPlatform.system}.hyprscreenshot
      hyprlock
      brightnessctl
    ];
  };
}
