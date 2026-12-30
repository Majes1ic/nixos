# Local speech-to-text: Super+V starts recording, Super+V again types what you
# said at the cursor. Everything runs on this machine, nothing is uploaded.
{
  lib,
  pkgs,
  config,
  ...
}:
let
  voxtype = lib.getExe config.services.voxtype.package;
  model = "large-v3-turbo";
in
{
  services.voxtype = {
    enable = true;
    package = pkgs.voxtype-vulkan; # GPU without needing a CUDA build
    loadModels = [ model ]; # ~1.6GB, downloaded once to ~/.local/share/voxtype
    settings = {
      state_file = "auto"; # needed by `voxtype record toggle`
      hotkey.enabled = false; # Hyprland handles the keys, see below
      audio = {
        max_duration_secs = 300;
        # Beeps on start/stop
        feedback = {
          enabled = true;
          theme = "subtle";
          volume = 0.5;
        };
      };
      whisper = {
        inherit model;
        language = "en";
        # Load the model when recording starts, so it doesn't hold VRAM while gaming
        on_demand_loading = true;
      };
      output.notification.on_transcription = false; # the text is already typed
      # Small pill with dots that move with your voice, see voxtype-osd/Dots.qml
      osd = {
        enabled = true;
        frontend = "quickshell"; # the only frontend nixpkgs ships a launcher for
        plugin_path = "${./voxtype-osd}";
        top_margin = 0.92; # how far down the screen, 0 to 1
      };
    };
    # nixpkgs leaves out the overlay's QML files and Quickshell itself. This PATH
    # replaces the module's own, so it repeats coreutils and which.
    environment = {
      VOXTYPE_OSD_QML_PATH = "${config.services.voxtype.package.src}/quickshell";
      PATH = lib.makeBinPath [
        config.services.voxtype.package
        pkgs.quickshell
        pkgs.coreutils
        pkgs.which
      ];
    };
  };

  wayland.windowManager.hyprland.extraConfig = ''
    -- Dictation: toggle recording / throw the recording away
    hl.bind("SUPER + V", hl.dsp.exec_cmd("${voxtype} record toggle"))
    hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("${voxtype} record cancel"))
  '';
}
