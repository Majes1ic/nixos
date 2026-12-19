{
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
    lua
    qpwgraph
    lazygit
    easyeffects
    yazi
    chatterino7
    wl-clipboard
    tor-browser
    feishin # Navidrome/Jellyfin music player
    fluxer-bin # chat; server (fluxer.908005.xyz) is added in-app, not configurable
  ];

  programs.firefox = {
    enable = true;
    configPath = "${config.xdg.configHome}/mozilla/firefox";
  };

  programs.mpv = {
    enable = true;
    config = {
      profile = "gpu-hq";
      hwdec = "auto";
      volume = "50";
    };
  };
  home.pointerCursor.enable = true;
  home.stateVersion = "26.05";
}
