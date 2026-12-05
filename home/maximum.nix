{
  lib,
  pkgs,
  config,
  ...
}:
{
  imports = [
    ./core.nix
    ./programs/vscode.nix
    ./programs/alacritty.nix
  ];

  home.packages =
    with pkgs;
    [
      kitty
      micro
      xdg-utils # because vs code doesn't work without it
      discord
      mumble
      qbittorrent
      qpwgraph # audio piping (patch panel)
      lua
      #zed-editor
      #      gnomeExtensions.easyeffects-preset-selector
      easyeffects
      jellyfin-mpv-shim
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
      bolt-launcher
    ]
    ++ [

      (makeDesktopItem {
        name = "broadcast-box";
        desktopName = "Broadcast Box";
        type = "Application";
        exec = "chromium --app=https://stream.908005.xyz";
        icon = pkgs.fetchurl {
          url = "https://avatars.githubusercontent.com/u/67584243?s=200&v=4";
          hash = "sha256-12eai258gfzlt+XT3mrHF9DvD9YlHf5yLjQFy8EbLFM=";
        };
      })
    ];

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    withRuby = false;
    withPython3 = false;

    extraPackages = with pkgs; [
      # Runtime dependencies
      fzf
      lua-language-server
      nixd
      nil
      stylua
      nixfmt
      ripgrep
      gnumake
      gcc
      luajit
      tree-sitter
    ];
  };
  xdg.configFile."nvim/init.lua".enable = lib.mkForce false;

  programs.claude-code = {
    enable = true;
    settings = {
      theme = "auto";
      permissions.deny = [
        "Bash(sudo:*)"
        "Bash(nixos-rebuild switch:*)"
        "Bash(rm -rf:*)"
      ];
    };
  };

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
