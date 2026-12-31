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

  # Open tasks, soonest due date first, tasks without one last (todoman can't put
  # those last itself). Takes `always` or `never` for colour.
  agendaTasks = pkgs.writeShellApplication {
    name = "agenda-tasks";
    runtimeInputs = [
      config.programs.todoman.package
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      tasks=$(todo --color "$1" list --sort due | tac)
      grep -vF '(no due date)' <<< "$tasks" || true
      grep -F '(no due date)' <<< "$tasks" || true
    '';
  };

  # The next 7 days (or `agenda 14d`), then open tasks by due date
  agenda = pkgs.writeShellApplication {
    name = "agenda";
    runtimeInputs = [
      agendaTasks
      config.programs.khal.package
      pkgs.coreutils
    ];
    text = ''
      color=never
      if [ -t 1 ]; then color=always; fi
      # Both are slow to start, so load the tasks while khal runs
      exec 3< <(agenda-tasks "$color")
      khal list today "''${1:-7d}"
      printf '\nTo-do\n'
      cat <&3
    '';
  };

  # Ticks off one line of the task list. Task numbers can change when a sync comes
  # in, so it does nothing if that exact line is no longer in the list.
  agendaDone = pkgs.writeShellApplication {
    name = "agenda-done";
    runtimeInputs = [
      agendaTasks
      config.programs.todoman.package
      pkgs.gnugrep
      pkgs.gnused
      pkgs.systemd
    ];
    text = ''
      read -r line <<< "$1" # trims spaces
      id=$(sed -nE 's/^\[ \] ([0-9]+) .*/\1/p' <<< "$line")
      [ -n "$id" ] || exit 0
      tasks=$(agenda-tasks never | sed 's/ *$//')
      grep -qxF -- "$line" <<< "$tasks" || exit 0
      todo "done" "$id"
      systemctl --user start --no-block vdirsyncer.service || true
    '';
  };

  # Events on top, tasks to pick from below. Opens with what it showed last time,
  # then refreshes. The copies are in memory only, so they are gone after a reboot.
  agendaMenu = pkgs.writeShellApplication {
    name = "agenda-menu";
    runtimeInputs = [
      agendaTasks
      agendaDone
      config.programs.khal.package
      pkgs.coreutils
      pkgs.fzf
      pkgs.gnused
    ];
    text = ''
      umask 077
      export AGENDA_CACHE="$XDG_RUNTIME_DIR/agenda"
      mkdir -p "$AGENDA_CACHE"
      touch "$AGENDA_CACHE/events" "$AGENDA_CACHE/tasks"
      # fzf runs these, so they must stay unexpanded here
      # shellcheck disable=SC2016
      events='khal --color list --day-format "{cyan}{bold}{name}, {date-long}{reset}" today 7d | tee "$AGENDA_CACHE/events"'
      # Grey numbers and cyan dates. Overdue dates stay red.
      # shellcheck disable=SC2016
      tasks='agenda-tasks always | sed -E "s/^\\[ \\] [0-9]+/\x1b[90m&\x1b[0m/; s/\x1b\[37m/\x1b[36m/" | tee "$AGENDA_CACHE/tasks"'
      SHELL=${pkgs.runtimeShell} fzf --ansi --no-sort --no-input --layout=reverse --no-info \
        --color='dark,fg:-1,bg:-1,gutter:-1,header:-1,fg+:#ffffff:bold,bg+:#303030,pointer:#268bd2,footer:#808080,footer-border:#808080' \
        --pointer='>' --gutter=' ' --header-border=none \
        --header="$(cat "$AGENDA_CACHE/events")" \
        --footer='d: tick off   j/k: move   q: close' \
        --bind "load:unbind(load)+bg-transform-header($events)+reload-sync($tasks)" \
        --bind "d:execute-silent(agenda-done {})+reload-sync($tasks)" \
        --bind 'j:down,k:up,q:abort,enter:ignore' \
        < "$AGENDA_CACHE/tasks" || true
    '';
  };

  # Opens the menu in a floating terminal, or closes it if it's already open
  agendaPopup = pkgs.writeShellApplication {
    name = "agenda-popup";
    runtimeInputs = [
      agendaMenu
      config.programs.alacritty.package
      pkgs.procps
    ];
    text = ''
      if pkill -f 'alacritty --class agenda-popup'; then exit; fi
      exec alacritty --class agenda-popup --title Agenda -e agenda-menu
    '';
  };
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

  home.packages = [ agenda ];

  # Super+Shift+Tab shows or hides the agenda
  wayland.windowManager.hyprland.extraConfig = lib.mkAfter ''
    hl.window_rule({
        match = { class = "^agenda-popup$" },
        float = true,
        center = true,
        size = { 900, 900 },
    })
    hl.bind("SUPER + SHIFT + TAB", hl.dsp.exec_cmd("${lib.getExe agendaPopup}"))
  '';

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
