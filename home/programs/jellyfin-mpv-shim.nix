{ pkgs, ... }:
{
  home.packages = [ pkgs.jellyfin-mpv-shim ];

  # When playback starts, mpv's Vulkan output and the graphics driver both ask
  # Hyprland to set up colour management for the same window. Hyprland rejects
  # the second one ("CM Surface already exists") and closes the window; the
  # shim then keeps running without one and won't reopen. Only matters for HDR.
  xdg.configFile."jellyfin-mpv-shim/mpv.conf".text = ''
    target-colorspace-hint=no
  '';
}
