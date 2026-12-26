# Fluxer desktop on Electron 45, from JManch's config. The bundled Electron 44
# has no ext-idle-notify-v1, so idle detection doesn't work on Hyprland. The
# package refuses to build once Fluxer bundles Electron 45: switch to
# pkgs.fluxer-bin then.
#
# Run `fluxer-update` to move to the newest Fluxer, then rebuild. The packaging
# is pinned separately. Not a flake input: fetch the repo and import only the
# package file. Bump rev and narHash together
# (`nix flake prefetch github:JManch/nixos/<rev>`).
{ config, pkgs, ... }:
let
  # Both lines are rewritten by fluxer-update
  fluxer = {
    version = "2026.1221.210856";
    hash = "sha256-VfaZ9Urv5z5HC4zkFD7vcu0D6Vc2jbFfbfhrYrh2YG0=";
  };

  baseUrl = "https://pkgs.fluxer.com/desktop/stable/linux/x64";

  src = builtins.fetchTree {
    type = "github";
    owner = "JManch";
    repo = "nixos";
    rev = "a6a89ea1e9f187e4fc10e453a7718b25286885c3";
    narHash = "sha256-QrZtoYbUAEul0kMFC4wnZj+33ezlb5WKPJfiCOZQNec=";
  };

  fluxer-update = pkgs.writeShellApplication {
    name = "fluxer-update";
    runtimeInputs = with pkgs; [
      curl
      gnugrep
      gnused
      jq
    ];
    text = ''
      file="${config.home.homeDirectory}/.config/nixos/home/programs/fluxer.nix"

      # "latest" redirects to a URL with the version in the file name
      redirect=$(curl -sSf --max-time 30 -o /dev/null -w '%{redirect_url}' "${baseUrl}/latest/appimage")
      new=$(grep -oP 'Fluxer-\K[0-9]+(\.[0-9]+)+(?=-linux)' <<<"$redirect" | head -n1) || true
      old=$(sed -n 's/^    version = "\(.*\)";$/\1/p' "$file")

      if [ -z "$new" ] || [ -z "$old" ]; then
        echo "Could not work out the versions (current: '$old', latest: '$new')" >&2
        exit 1
      fi
      if [ "$new" = "$old" ]; then
        echo "Fluxer $old is already the newest version"
        exit 0
      fi

      hash=$(nix store prefetch-file --json --name "fluxer-$new.AppImage" \
        "${baseUrl}/$new/appimage" | jq -er .hash)
      sed -i \
        -e "s|^    version = \".*\";$|    version = \"$new\";|" \
        -e "s|^    hash = \".*\";$|    hash = \"$hash\";|" \
        "$file"
      echo "Fluxer $old -> $new. Rebuild to install it."
    '';
  };
in
{
  home.packages = [
    fluxer-update
    (pkgs.callPackage "${src}/packages/fluxer-electron45.nix" {
      # The package reads its version and AppImage from JManch's pins; pass ours
      pins = {
        fluxer-desktop = pkgs.fetchurl {
          name = "fluxer-${fluxer.version}.AppImage";
          url = "${baseUrl}/${fluxer.version}/appimage";
          inherit (fluxer) hash;
        };
        _meta.fluxer-desktop = { inherit (fluxer) version; };
      };
    })
  ];
}
