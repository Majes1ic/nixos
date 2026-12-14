{
  programs.alacritty = {
    enable = true;

    settings = {
      mouse.hide_when_typing = true;

      scrolling.history = 10000;

      # Shift+Enter sends ESC+CR, so it inserts a newline in Claude Code's
      # prompt instead of submitting. (Nix strings have no \u escape, so build
      # the real control characters via JSON.)
      keyboard.bindings = [
        {
          key = "Return";
          mods = "Shift";
          chars = builtins.fromJSON ''"\u001b\r"'';
        }
      ];

      window = {
        padding = {
          x = 6;
          y = 6;
        };
        dynamic_padding = true;
        decorations = "none";
        opacity = 0.7;
        dynamic_title = true;
      };

      cursor = {
        blink_interval = 500;
        style = {
          shape = "Beam";
          blinking = "On";
        };
      };
    };
  };
}
