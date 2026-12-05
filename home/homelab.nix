{ pkgs, ... }:
{
  imports = [
    ./core.nix
    ./programs/nvf
  ];

  home.packages = with pkgs; [
    micro
  ];

  home.stateVersion = "24.05";
}
