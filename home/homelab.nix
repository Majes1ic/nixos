{ pkgs, ... }:
{
  imports = [
    ./core.nix
    ./programs/nvf
    ./programs/claude-code.nix
  ];

  home.packages = with pkgs; [
    micro
  ];

  home.stateVersion = "24.05";
}
