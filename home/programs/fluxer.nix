# Fluxer desktop on Electron 45, from JManch's config. The bundled Electron 44
# has no ext-idle-notify-v1, so idle detection doesn't work on Hyprland.
# Not a flake input: fetch the repo and import only the package file. Bump rev
# and narHash together (`nix flake prefetch github:JManch/nixos/<rev>`); the
# AppImage version and hash come from that rev's npins/sources.json.
# The server (fluxer.908005.xyz) is added in-app, it isn't configurable.
{ pkgs, ... }:
let
  src = builtins.fetchTree {
    type = "github";
    owner = "JManch";
    repo = "nixos";
    rev = "a4d5b6bec2dda21da9231bcebec661c7185c8017";
    narHash = "sha256-DhMbB4pV2OdyQD1o9aaJ2DxcFMwGJ/ZDA3czpNnBGQs=";
  };
  pins = (builtins.fromJSON (builtins.readFile "${src}/npins/sources.json")).pins;
in
{
  home.packages = [
    (pkgs.callPackage "${src}/packages/fluxer-electron45.nix" {
      sources = { inherit (pins) fluxer-desktop; };
    })
  ];
}
