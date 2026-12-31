# Radicale password for vdirsyncer, see home/programs/khal.nix
{ username, ... }:
{
  age.secrets.radicalePassword = {
    file = ../../secrets/radicalePassword.age;
    owner = username;
  };
}
