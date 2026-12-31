let
  maximum = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILXXsn0Q4UzpMAnYa5b2TE5KxTeBjLy0ck4eIwekD93b root@maximum";
  homelab = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBrHg11XOCtV+oktl/erPg4VrmOohP0WksQiJqGKwQ0C root@homelab";
  zbook = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOnsTpx3A7NYrbejAJXfXsQ6qo5d9mD9HB5sfC0VgOSM root@zbook";
  probook = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIG2niFnZTeM9yMg7PQpljM3zxZIZjglpW2bKgtiBTRq root@probook";

in
{
  "usrPass.age".publicKeys = [
    maximum
    homelab
    zbook
    probook
  ];
  "porkbunVars.age".publicKeys = [
    homelab
  ];
  # slskd env file, see modules/services/music.nix
  "musicVars.age".publicKeys = [ homelab ];

  # htpasswd line (bcrypt) for Radicale, see modules/services/calendar.nix
  "radicaleHtpasswd.age".publicKeys = [ homelab ];

  # Radicale password of `tom`, see modules/programs/calendar-client.nix
  "radicalePassword.age".publicKeys = [
    maximum
    probook
  ];

  # env files, see modules/services/ntfy.nix and claude-prompts.nix
  "ntfyVars.age".publicKeys = [ homelab ];
  "todoReminderVars.age".publicKeys = [ homelab ];

  # Sonos speaker addresses, see modules/services/home-assistant.nix
  "homeAssistantSonos.age".publicKeys = [ homelab ];

  # Restic backups (modules/services/backups.nix, see docs/backups.md).
  # Consider adding your personal SSH key here too, otherwise these can only
  # be decrypted with homelab's host key, which you lose with the machine.
  # Repo password for the local repo and the off-site copy
  "resticPassword.age".publicKeys = [ homelab ];
  # rest:http://homelab:<pw>@127.0.0.1:8000/homelab/
  "resticRepository.age".publicKeys = [ homelab ];
  # htpasswd lines (bcrypt) for the REST server users homelab and josh
  "resticHtpasswd.age".publicKeys = [ homelab ];
  # rest:http://<user>:<pw>@<friend-wg-ip>:<port>/<user>/ (from the friend).
  # Only needed once custom.services.backups.remoteCopy.enable = true.
  "resticRemoteRepository.age".publicKeys = [ homelab ];
}
