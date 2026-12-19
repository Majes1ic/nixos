{
  lib,
  pkgs,
  config,
  ...
}:
{
  imports = [
    ./core.nix
    ./programs/nvf
    ./programs/jellyfin-mpv-shim.nix
    ./programs/claude-code.nix
    ./programs/zellij.nix
    ./programs/alacritty.nix
  ];

  home.packages = with pkgs; [
    kitty
    discord
    mumble
    qbittorrent
    qpwgraph # audio piping (patch panel)
    lua
    #zed-editor
    #      gnomeExtensions.easyeffects-preset-selector
    easyeffects
    #jellyfin-media-player
    lazygit
    #bottles
    winbox4
    wl-clipboard
    chromium
    tor
    tor-browser
    #      teamspeak5_client
    chatterino7
    yazi
    #linux-wallpaperengine
    (pkgs.prismlauncher.override {
      jdks = [
        jdk8
        jdk17
        jdk21
        jdk25
      ];
    })
    (pkgs.heroic.override {
      extraPkgs =
        pkgs': with pkgs'; [
          gamescope
          gamemode
        ];
    })
    halloy
    feishin # Navidrome/Jellyfin music player
    fluxer-bin # chat; server (fluxer.908005.xyz) is added in-app, not configurable
    bolt-launcher
  ];

  programs.firefox = {
    enable = true;
    configPath = "${config.xdg.configHome}/mozilla/firefox";
  };

  programs.obs-studio = {
    enable = true;
    plugins = [
      pkgs.obs-studio-plugins.obs-pipewire-audio-capture
    ];
    package = pkgs.obs-studio.override { cudaSupport = true; };
  };

  programs.mpv = {
    enable = true;
    config = {
      profile = "gpu-hq";
      hwdec = "auto";
      volume = "50";
    };
  };

  programs.mangohud = {
    enable = true;
    settings = {
      full = true;
    };
  };

  home.pointerCursor.enable = true;
  home.stateVersion = "23.05";
}
