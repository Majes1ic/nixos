{ pkgs, ... }:
{
  home.packages = [ pkgs.jellyfin-mpv-shim ];

  # With Vulkan output, mpv and the graphics driver both ask Hyprland to set up
  # colour management for the same window; Hyprland rejects the second one
  # ("CM Surface already exists") and closes the window, leaving the shim
  # running without one. OpenGL output leaves it to mpv alone, so mpv can still
  # send the colour-space hint and Hyprland's cm_auto_hdr can switch the screen
  # to HDR for fullscreen HDR video. If it crashes again, replace both lines
  # with `target-colorspace-hint=no` (HDR is then tone-mapped to SDR).
  xdg.configFile."jellyfin-mpv-shim/mpv.conf".text = ''
    gpu-api=opengl
    target-colorspace-hint=auto
  '';
}
