# Installs the nvf-built Neovim (configured in ./config.nix) via home-manager.
{ inputs, ... }:
{
  imports = [ inputs.nvf.homeModules.default ];

  programs.nvf = {
    enable = true;
    defaultEditor = true;
    settings.imports = [ ./config.nix ];
  };
}
