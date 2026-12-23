{ pkgs, username, ... }:
{
  programs.home-manager.enable = true;

  home = {
    username = "${username}";
    homeDirectory = "/home/${username}";
    packages = with pkgs; [
      unzip
      zip
      tree
      wget
      nerd-fonts.fira-code
      btop
    ];
  };

  programs.git = {
    enable = true;
    settings.user = {
      name = "Majes1ic";
      email = "tom.awdry8@gmail.com";
    };
  };

  # `gh auth login` once per machine; gh then acts as git's credential
  # helper so HTTPS pushes to GitHub just work.
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  fonts.fontconfig.enable = true;

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    enableCompletion = true;
    syntaxHighlighting.enable = true;
  };

  programs.starship = {
    enable = true;

    settings = {
      add_newline = false;
      scan_timeout = 100; # ms, default 30
    };
  };
}
