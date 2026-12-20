# joshua: this is terrible and should be replaced with some sort of desktop
# option for each host. you dont use a custom option namespace though and I cba
# to implement that now so this will have to do.
{ desktop }:
{ username, ... }:
{
  services.openssh = {
    enable = true;
    openFirewall = true;

    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      AllowUsers = [
        username
        "root"
      ];
    };

    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };

  # Use a graphical agent on desktops and the cli openssh agent on servers
  services.gnome.gcr-ssh-agent.enable = desktop;
  programs.ssh = {
    startAgent = !desktop;
    agentTimeout = "12h";
    extraConfig = ''
      AddKeysToAgent 12h

      # MikroTik router (living room)
      Host mikrotik
        HostName 192.168.88.1
        User claude
        IdentityFile ~/.ssh/mikrotik_claude
        IdentitiesOnly yes
    '';

    knownHosts.mikrotik = {
      hostNames = [
        "mikrotik"
        "192.168.88.1"
      ];
      publicKey = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDD1Jy1QV6lR5OR2dE3itskj1VTj/cQB+Z9zGasyf0FEnYBHK+vrdA3KY4szwpoVYg4YsxCvbY9tDx5qwTBnp4ElSLfMGS5UvTcclAs8icGR10epID50u2jTOeZTDV/DTT3dfHHlyvVN2Sikv3m2GYtBw5NkfEuh1/PAh5VABUb+1ZtMgv3Er3EFqeDpMm3GAo44nMXL222mhKbJVgcp+HpVV17n5wAmq3KLLtOhQjkwENC7naEjm1M7ms9r57JG5m+Hc+/gqUEz2H1XQSG9ub/gmjlzrnFLfnEZI5ICvKciy5VAs4RZLx1JhZ7e9TXC3hqgKvnWfWVqfvU/BxBNnM1";
    };
  };

  networking.firewall.interfaces = {
    # wg-discord.allowedTCPPorts = [ 22 ];
    wg-home.allowedTCPPorts = [ 22 ];
  };

  users.users.${username}.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHZ6ElOfDAOSAuRKSh8TOGmg9QQFbb1YLz5nRNZYCFqL one"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICr5cEtrhk3j6mIbmas/ZnG8zZatmrndCkE2MxGBKONM tom@probook"
  ];
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPcz8AAM0lFLJU3xNTaAOpK9HX/oDR92jC5tPOdpKsbh homelab-rootkey"
  ];
}
