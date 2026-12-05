{
  pkgs,
  config,
  ...
}:
{
  imports = [
    ./core.nix
    ./programs/nvf
  ];

  home.packages = with pkgs; [
    alacritty
    kitty
    discord
    lua
    qpwgraph
    lazygit
    jellyfin-mpv-shim
    easyeffects
    yazi
    chatterino7
    wl-clipboard
    tor-browser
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
