{
  lib,
  pkgs,
  config,
  ...
}:
let
  # zjstatus status bar, styled like the waybar "bare-brackets" theme:
  # grey [ brackets ] and / separators, white text, the active tab as an
  # inverted block.
  #   [ 1 2 3 ]                        [ locked / main / 21:04 ]
  zjstatusWasm = pkgs.zellijPlugins.zjstatus;
  zjstatus = "file:${zjstatusWasm}";
  grey = "#808080";
in
{
  programs.zellij = {
    enable = true;
    # Don't autostart zellij in every zsh; run `zellij` (or `zellij a`) when
    # you want it.
    enableZshIntegration = false;

    settings = {
      theme = "mono";
      default_layout = "brackets";

      # Start in locked mode so zellij passes every key straight through
      # (Claude Code uses Ctrl+o/t/s/g, which zellij grabs in normal mode).
      # Ctrl+g unlocks, then the usual Ctrl+p/t/n/... modes work, and Esc or
      # Enter in a mode drops back to locked.
      default_mode = "locked";

      ui.pane_frames.rounded_corners = false;
      simplified_ui = true;
      show_startup_tips = false;
      show_release_notes = false;
      show_setup_screen = false;
      mouse_mode = true;
      copy_on_select = true;
      copy_command = "wl-copy";
      scroll_buffer_size = 10000;
    };

    # Black-and-white palette to match waybar/hyprlock/dunst; pane frames use
    # "green" for focus, so that's white here.
    themes.mono = ''
      themes {
        mono {
          fg "#ffffff"
          bg "#404040"
          black "#000000"
          red "#ff3b3b"
          green "#ffffff"
          yellow "#ffcc00"
          blue "#ffffff"
          magenta "#ffffff"
          cyan "#ffffff"
          white "#ffffff"
          orange "#ffcc00"
        }
      }
    '';

    layouts.brackets = ''
      layout {
        default_tab_template {
          children
          pane size=1 borderless=true {
            plugin location="${zjstatus}" {
              format_left   "#[fg=${grey}][{tabs}#[fg=${grey}]]"
              format_center ""
              format_right  "#[fg=${grey}][ {mode}#[fg=${grey}]/ #[fg=#ffffff,bold]{session} #[fg=${grey}]/ {datetime}#[fg=${grey}]]"
              format_space  ""

              hide_frame_for_single_pane "true"
              border_enabled "false"

              mode_locked      "#[fg=${grey}]locked "
              mode_normal      "#[fg=#000000,bg=#ffffff,bold] normal #[bg=default] "
              mode_pane        "#[fg=#000000,bg=#ffffff,bold] pane #[bg=default] "
              mode_tab         "#[fg=#000000,bg=#ffffff,bold] tab #[bg=default] "
              mode_resize      "#[fg=#000000,bg=#ffffff,bold] resize #[bg=default] "
              mode_move        "#[fg=#000000,bg=#ffffff,bold] move #[bg=default] "
              mode_scroll      "#[fg=#000000,bg=#ffffff,bold] scroll #[bg=default] "
              mode_search      "#[fg=#000000,bg=#ffffff,bold] search #[bg=default] "
              mode_enter_search "#[fg=#000000,bg=#ffffff,bold] search #[bg=default] "
              mode_session     "#[fg=#000000,bg=#ffffff,bold] session #[bg=default] "
              mode_rename_tab  "#[fg=#000000,bg=#ffffff,bold] rename #[bg=default] "
              mode_rename_pane "#[fg=#000000,bg=#ffffff,bold] rename #[bg=default] "
              mode_default_to_mode "normal"

              tab_normal              "#[fg=#b0b0b0] {index} "
              tab_normal_fullscreen   "#[fg=#b0b0b0] {index}+ "
              tab_active              "#[fg=#000000,bg=#ffffff,bold] {index} #[bg=default]"
              tab_active_fullscreen   "#[fg=#000000,bg=#ffffff,bold] {index}+ #[bg=default]"

              datetime          "#[fg=#ffffff]{format} "
              datetime_format   "%H:%M"
              datetime_timezone "Europe/London"
            }
          }
        }
      }
    '';

    # Alt shortcuts that also work in locked mode, for the everyday stuff.
    # (Hyprland uses Super, so Alt is free; Claude Code only takes Alt+p/t/m.)
    extraConfig = ''
      keybinds {
        shared {
          bind "Alt n" { NewPane; }
          bind "Alt f" { ToggleFloatingPanes; }
          bind "Alt h" { MoveFocusOrTab "Left"; }
          bind "Alt l" { MoveFocusOrTab "Right"; }
          bind "Alt j" { MoveFocus "Down"; }
          bind "Alt k" { MoveFocus "Up"; }
          bind "Alt =" { Resize "Increase"; }
          bind "Alt -" { Resize "Decrease"; }
          bind "Alt w" { NewTab; }
          bind "Alt x" { CloseFocus; }
          bind "Alt z" { ToggleFocusFullscreen; }
        }
      }
    '';
  };

  # zjstatus asks for permissions on first load, as a y/n prompt squeezed
  # into the 1-line bar, and asks again whenever its store path changes.
  # Grant them up front. zellij writes this file too (for other plugins), so
  # append rather than manage it.
  home.activation.zellijGrantZjstatus = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    perms="${config.xdg.cacheHome}/zellij/permissions.kdl"
    if ! grep -qsF '"${zjstatusWasm}"' "$perms"; then
      run mkdir -p "$(dirname "$perms")"
      run sh -c 'printf "%s\n" "\"${zjstatusWasm}\" {" "    ReadApplicationState" "    ChangeApplicationState" "    RunCommands" "}" >> "$1"' _ "$perms"
    fi
  '';
}
