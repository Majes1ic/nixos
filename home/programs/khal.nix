# Terminal calendar and to-do list: `ikhal` to browse events, `todo` for tasks,
# `agenda` for both. vdirsyncer keeps local copies in ~/.local/share/calendars in
# step with Radicale.
#
# Once per machine: put the Radicale password in the file below (chmod 600), then
# run `vdirsyncer discover && vdirsyncer sync`. The timer does nothing before that.
{
  lib,
  pkgs,
  config,
  ...
}:
let
  passwordFile = "${config.xdg.configHome}/radicale/tom-password";
in
{
  accounts.calendar = {
    basePath = "${config.xdg.dataHome}/calendars";
    accounts.radicale = {
      remote = {
        type = "caldav";
        url = "https://calendar.494203.xyz/tom/";
        userName = "tom";
        passwordCommand = [
          (lib.getExe' pkgs.coreutils "cat")
          passwordFile
        ];
      };
      vdirsyncer = {
        enable = true;
        collections = [ "from a" ]; # every calendar on the server
        itemTypes = [
          "VEVENT" # khal
          "VTODO" # todoman
        ];
        metadata = [
          "color"
          "displayname"
        ];
      };
      khal = {
        enable = true;
        type = "discover";
      };
    };

    # Bank holidays in England and Wales, read-only
    accounts.holidays = {
      remote = {
        type = "http";
        url = "https://www.gov.uk/bank-holidays/england-and-wales.ics";
      };
      vdirsyncer = {
        enable = true;
        conflictResolution = "remote wins";
      };
      khal = {
        enable = true;
        readOnly = true;
        color = "#f2a0b5";
      };
    };
  };

  programs.vdirsyncer.enable = true;
  services.vdirsyncer.enable = true; # every 5 minutes
  # Written by `vdirsyncer discover`
  systemd.user.services.vdirsyncer.Unit.ConditionPathExists =
    "${config.programs.vdirsyncer.statusPath}/calendar_radicale.collections";

  programs.todoman = {
    enable = true;
    glob = "radicale/todo"; # the only list with tasks
    extraConfig = ''
      date_format = "%d/%m/%Y"
      time_format = "%H:%M"
      default_list = "To-do"
      default_due = 0  # no due date unless given
    '';
  };

  # The next 7 days (or `agenda 14d`), then open tasks, highest priority first
  home.packages = [
    (pkgs.writeShellApplication {
      name = "agenda";
      runtimeInputs = [
        config.programs.khal.package
        config.programs.todoman.package
        pkgs.coreutils
      ];
      text = ''
        khal list today "''${1:-7d}"
        printf '\nTo-do\n'
        # todoman puts the most important last, and its --no-reverse mixes up tasks
        # without a priority, so flip the list. The pipe would turn colour off.
        color=never
        if [ -t 1 ]; then color=always; fi
        todo --color "$color" list | tac
      '';
    })
  ];

  programs.khal = {
    enable = true;
    locale = {
      dateformat = "%d/%m";
      longdateformat = "%d/%m/%Y";
      timeformat = "%H:%M";
      datetimeformat = "%d/%m %H:%M";
      longdatetimeformat = "%d/%m/%Y %H:%M";
      weeknumbers = "right";
    };
    settings = {
      default.highlight_event_days = true;
      view = {
        # Time and title only. Press Enter on an event for the rest.
        agenda_event_format = "{calendar-color}{cancelled}{start-end-time-style}  {title}{repeat-symbol}{reset}";
        event_format = "{calendar-color}{cancelled}{start}-{end}  {title}{repeat-symbol}{reset}";
        blank_line_before_day = true;
      };
      # Solarized accents on the terminal's own (see-through) background. Events
      # take the colour of their calendar, which is set in Radicale.
      palette =
        let
          # 16-colour names first, then the exact colours
          text = fg: hex: "${fg}, '', '', '${hex}', ''";
          block = fg: bg: hexFg: hexBg: "${fg}, ${bg}, standout, '${hexFg}', '${hexBg}'";
          normal = text "light gray" "#d0d0d0";
          bright = text "white" "#ffffff";
          dim = text "dark gray" "#808080";
          blue = text "light blue" "#268bd2";
          cyan = text "dark cyan" "#2aa198";
          yellow = text "yellow" "#b58900";
          orange = text "light red" "#cb4b16";
          selected = block "white" "dark blue" "#ffffff" "#268bd2";
          field = block "white" "dark gray" "#ffffff" "#303030";
        in
        {
          inherit bright;
          header = cyan;
          footer = dim;
          "line header" = bright;
          "alt header" = bright;
          caption = blue;
          list = normal;
          "list focused" = selected;
          "reveal focus" = selected;
          edit = field;
          "edit focus" = selected;
          editbx = field;
          editcp = selected;
          button = field;
          "button focused" = selected;
          popupbg = field;
          popupper = field;
          today = block "white" "dark magenta" "#ffffff" "#d33682";
          "today focus" = selected;
          "date header" = cyan;
          "date header focused" = yellow;
          "date header selected" = yellow;
          dayname = blue;
          monthname = orange;
          weeknumber_right = dim;
          mark = field;
          frame = dim;
          "frame focus" = bright;
          "frame focus color" = bright;
          "frame focus top" = bright;
          alert = text "light red" "#ff5f5f";
        };
    };
  };
}
