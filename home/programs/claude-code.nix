{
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
}
