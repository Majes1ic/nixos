{ lib, pkgs, ... }:
let
  # Nerd Font branch glyph (nf-pl-branch) via JSON, as in hyprland.nix.
  branchIcon = builtins.fromJSON ''"\ue0a0"'';

  # Status line in the waybar "bare-brackets" style: white text, dim
  # brackets and slashes, no background. Claude Code pipes a JSON blob of
  # session info into stdin; any missing field is just dropped from the line.
  #   [ Opus 5.5 / nixos  main* / ctx 42% / +12 -3 ]
  statusLine = pkgs.writeShellScript "claude-statusline" ''
    input=$(cat)
    jq() { printf '%s' "$input" | ${lib.getExe pkgs.jq} -r "$1 // empty"; }

    dim=$'\e[2m' bold=$'\e[1m' rst=$'\e[0m'
    yellow=$'\e[33m' red=$'\e[31m'

    model=$(jq '.model.display_name')
    dir=$(jq '.workspace.current_dir')
    ctx=$(jq '.context_window.used_percentage')
    added=$(jq '.cost.total_lines_added')
    removed=$(jq '.cost.total_lines_removed')

    parts=()
    [ -n "$model" ] && parts+=("$bold$model$rst")

    if [ -n "$dir" ]; then
      seg="''${dir##*/}"
      branch=$(${lib.getExe pkgs.git} -C "$dir" --no-optional-locks branch --show-current 2>/dev/null)
      if [ -n "$branch" ]; then
        dirty=$(${lib.getExe pkgs.git} -C "$dir" --no-optional-locks status --porcelain 2>/dev/null | head -c1)
        seg+=" $dim${branchIcon}$rst $branch''${dirty:+$dim*$rst}"
      fi
      parts+=("$seg")
    fi

    if [ -n "$ctx" ]; then
      pct=''${ctx%.*}
      colour=""
      [ "$pct" -ge 60 ] && colour=$yellow
      [ "$pct" -ge 85 ] && colour=$red
      parts+=("''${dim}ctx$rst $colour$pct%$rst")
    fi

    if [ -n "$added$removed" ] && [ "''${added:-0}''${removed:-0}" != "00" ]; then
      parts+=("+''${added:-0} $dim-''${removed:-0}$rst")
    fi

    sep=" $dim/$rst "
    out=""
    for p in "''${parts[@]}"; do out+="''${out:+$sep}$p"; done
    printf '%s[%s %s %s]%s' "$dim" "$rst" "$out" "$dim" "$rst"
  '';
in
{
  programs.claude-code = {
    enable = true;
    settings = {
      model = "claude-opus-5-6";

      # The -ansi themes use the terminal's own 16 colours, so Claude Code
      # sits on alacritty's transparent background instead of painting its own.
      theme = "dark-ansi";

      statusLine = {
        type = "command";
        command = toString statusLine;
        padding = 0;
      };

      spinnerTipsEnabled = false;
      spinnerVerbs = {
        mode = "replace";
        verbs = [
          "Ricing"
          "Flaking"
          "Evaluating"
          "Rebuilding"
          "Garbage-collecting"
          "Pinning"
          "Overlaying"
          "Deriving"
          "Substituting"
          "Hashing"
          "Bracketing"
        ];
      };

      showTurnDuration = true;

      # /voice can't save its own toggle: settings.json is a read-only store path.
      voice = {
        enabled = true;
        mode = "hold";
      };

      # Same as the Dynamic workflows row in /config; needed for /effort ultracode.
      enableWorkflows = true;

      permissions.deny = [
        "Bash(sudo:*)"
        "Bash(nixos-rebuild switch:*)"
        "Bash(rm -rf:*)"
      ];
    };
  };
}
