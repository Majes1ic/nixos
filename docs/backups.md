# Backups

Restic backups for `homelab`, modelled on josh-nixos
(`modules/nixos/system/backups/`). Everything lives in
`modules/services/backups.nix`. Each service declares its own
`custom.backups.<name>` next to its config.

```
 service modules ── custom.backups.<name> ──► restic-backups-<name>  (one job per service, tag <name>)
                                                  │ rest:http://127.0.0.1:8000/homelab/
                                                  ▼
            restic REST server on homelab, port 8000 (--private-repos)
              ├─ /data/backups/homelab   my repo           (ZFS, quota 1T, 14 daily snapshots)
              └─ /data/backups/josh      Josh's off-site   (ZFS, quota 250G, 30 daily snapshots)
                      ▲ firewall: port 8000 open on wg-discord only
                    Josh

 restic-remote-copy (template, disabled) ── restic copy over wg-discord ──► Josh's server /tom/
```

| What | When | Unit |
|---|---|---|
| Each service backup | 03:00 + random delay up to 1h | `restic-backups-<name>` |
| Local forget/prune/check (500M sample) | 05:00 | `restic-maintenance` |
| Copy to Josh (once enabled) | 05:30 | `restic-remote-copy` |
| Off-site forget/prune/check (once enabled) | Sun 07:00 | `restic-remote-maintenance` |
| ZFS snapshots of the repo datasets | daily | `sanoid` |

Retention for both repos is 7 daily, 4 weekly, 6 monthly and 3 yearly, per
host and tag.

The REST server listens on all interfaces. The firewall only opens port 8000
on `wg-discord`, so it is reachable from homelab itself and over the tunnel.
It is not behind Caddy.

The datasets are declared in `hosts/homelab/disko.nix`. **Never run disko's
format modes on homelab**; that file only generates `fileSystems`.

## What is backed up

| Job | Paths | Notes |
|---|---|---|
| immich | `/data/media/immich` | excludes `thumbs/`, `encoded-video/`; **local only** (`offsite = false`) |
| immich-db | `/var/backup/immich-db` (pg_dump) | albums, faces, metadata; goes off-site |
| jellyfin | `/var/lib/jellyfin` | users, watch history, settings; artwork (`metadata/`) excluded, stopped |
| qbittorrent-nox | `/var/lib/qbittorrent-nox` | settings and torrent list, stopped |
| filebrowser | `/var/lib/filebrowser`, `/data/srv/caddyfileserver` | stopped |
| calibre-web | `/var/lib/calibre-web` | app DB only, stopped |
| unifi | `/var/lib/unifi` | includes the embedded MongoDB, stopped |
| memos, trilium | `/var/lib/memos`, `/var/lib/trilium` | stopped |
| uptime-kuma, seerr, prowlarr | `/var/lib/private/…` | DynamicUser, stopped |
| radarr, sonarr, bazarr | `/var/lib/…` | MediaCover and logs excluded, stopped |
| radicale | `/var/lib/radicale` | |
| nix-serve | `/var/cache-priv-key.pem` | binary cache signing key |
| libvirt | `/var/lib/libvirt` | VM disk images excluded |
| host-keys | SSH host key, `/etc/wireguard`, `~tom/.wireguard` | the SSH host key decrypts all agenix secrets |
| home-assistant | its configDir | only while HA is enabled |

Not backed up: the rest of `/data/media`, caches, Caddy certificates,
Redis, bentopdf (stateless), and home directories.

## First-run steps

### 1. ZFS datasets

`homelab-zpool-1/data/backups` already exists, with `compression=zstd` and
`mountpoint=none`. Make the datasets match `disko.nix` **before** switching,
because the new `fileSystems` entries refer to them:

```sh
sudo zfs set mountpoint=/data/backups recordsize=1M homelab-zpool-1/data/backups
sudo zfs create -o quota=1T homelab-zpool-1/data/backups/homelab
sudo zfs create -o quota=250G homelab-zpool-1/data/backups/josh
zfs list -r -o name,mountpoint,quota,compression,recordsize homelab-zpool-1/data/backups
```

`/data/backups` is currently an empty directory on the root disk; the dataset
mounts over it. All ZFS mounts are `nofail`, so a missing pool won't block
boot. `restic-rest-server` has `RequiresMountsFor` on both repo datasets, so it
never writes onto the root disk.

The quota on `josh` includes the 30 days of snapshots. Space he frees by
pruning only comes back once those snapshots expire, but anything he deletes
stays recoverable here for 30 days. List the snapshots with
`zfs list -t snapshot -r homelab-zpool-1/data/backups`.

### 2. Secrets

Optionally, first add your personal SSH key to the restic entries in
`secrets/secrets.nix` and run `agenix -r` in `secrets/`. Otherwise only
homelab's host key can decrypt them.

Use hex passwords so nothing needs URL-escaping:

```sh
cd ~/.config/nixos/secrets
nix shell nixpkgs#apacheHttpd nixpkgs#openssl

openssl rand -hex 32   # REPO_PASSWORD
openssl rand -hex 32   # HOMELAB_PASSWORD (REST login for my repo)
openssl rand -hex 32   # JOSH_PASSWORD    (REST login for Josh)

agenix -e resticPassword.age     # contents: REPO_PASSWORD
agenix -e resticRepository.age   # contents: rest:http://homelab:HOMELAB_PASSWORD@127.0.0.1:8000/homelab/
htpasswd -nB homelab             # prompts; enter HOMELAB_PASSWORD
htpasswd -nB josh                # prompts; enter JOSH_PASSWORD
agenix -e resticHtpasswd.age     # contents: the two lines printed above

git add *.age                    # flakes only see files tracked by git
```

**Put REPO_PASSWORD in your password manager.** The agenix copies die with
homelab's host key, so without it the off-site copy is useless.

### 3. Deploy and test

```sh
nixos-rebuild build --flake .#homelab && cat result/etc/fstab   # / and /boot now by-partuuid, same partitions
sudo nixos-rebuild switch --flake .#homelab
systemctl status restic-rest-server.socket
sudo systemctl start restic-backups-host-keys   # small job; initialises the repo
backup-snapshots
backup-all                                      # the rest, in the background
backup-logs
```

The old setup (`modules/services/backup.nix`, `/root/restic-password`) is
gone. `/data/backups` was empty, so there's nothing to migrate. Delete
`/root/restic-password` once you're happy.

### 4. Failure notifications (Uptime Kuma)

Create a **Push** monitor with a heartbeat interval of 93600 s (26 h). Put its
URL, **without** `?status=up&msg=OK&ping=`, in
`custom.services.backups.uptimeKumaPushUrl` in `hosts/homelab/default.nix`.

- A failed backup, maintenance or copy unit pushes `down`.
- A successful maintenance or copy pushes `up`, but only if no `restic-*` unit
  is still failed.
- If nothing reports for 26 h, Kuma alerts anyway.

## Off-site swap with Josh

### Send Josh (over Signal or similar)

- URL: `rest:http://josh:<JOSH_PASSWORD>@10.0.0.9:8000/josh/`
- User `josh`. The path must be `/josh/`, because the server uses
  `--private-repos`.
- He has a 250 GB quota, which includes my snapshots (see above).
- The server is only reachable over wg-discord. Plain HTTP is fine, because
  WireGuard encrypts the link and restic encrypts the data.

### What Josh adds to his config

**A copy job to my server.** This mirrors his `restic-remote-copy`, with a new
secret holding the URL above:

```nix
systemd.services.restic-copy-tom = {
  wants = [ "network-online.target" ];
  after = [ "network-online.target" "restic-repo-maintenance.service" ];
  path = [ pkgs.restic ];
  environment = {
    RESTIC_CACHE_DIR = "/var/cache/restic";
    RESTIC_FROM_REPOSITORY_FILE = resticRepositoryFile.path;
    RESTIC_FROM_PASSWORD_FILE = resticPasswordFile.path;
    RESTIC_REPOSITORY_FILE = config.age.secrets.resticTomRepository.path;
    RESTIC_PASSWORD_FILE = resticPasswordFile.path;
  };
  preStart = "restic cat config --no-lock >/dev/null || restic init --copy-chunker-params";
  serviceConfig.Type = "oneshot";
  serviceConfig.ExecStart = "${lib.getExe pkgs.restic} copy --retry-lock 5m";
  startAt = "*-*-* 06:00:00";
};
```

He should also schedule a weekly `forget --prune` and `check`, like his
`restic-remote-maintenance`.

**A space for me on his server:**

- His `services.restic.server` already listens on port 8090. He needs to open
  it on the tunnel with
  `networking.firewall.interfaces.wg-discord.allowedTCPPorts = [ 8090 ];`.
- He needs to add a `tom` line to his htpasswd secret.
- For `--private-repos` he has to move his own repo from the root of his
  `dataDir` into `dataDir/<his user>/` and update its URL, or run a second
  rest-server instance just for me.
- Ideally he also gives my repo a quota and snapshots, as I do for him.

### What gets copied

`restic-remote-copy` only copies jobs with `offsite = true`, which is the
default. The Immich photo library is excluded to save Josh's space, so **the
photos have no off-site copy**. The local repo shares `homelab-zpool-1` with
the originals, so losing that pool or the machine loses both. To send a job
off-site later, remove its `offsite = false`. Snapshots that are already local
get copied on the next run.

### Enabling my side (currently a template)

Once Josh sends his wg IP, port and credentials:

1. `agenix -e resticRemoteRepository.age` with contents
   `rest:http://tom:<PW>@<JOSH_WG_IP>:<PORT>/tom/`, then `git add` it. Also
   put this URL in your password manager.
2. Set `custom.services.backups.remoteCopy.enable = true;` in
   `hosts/homelab/default.nix` and switch.
3. Seed it by hand. The first copy is mostly the Immich library and can take
   days:
   `sudo systemctl start --no-block restic-remote-copy; journalctl -fu restic-remote-copy`.

## Restoring

### Interactive helper

```sh
sudo backup-restore
```

1. Pick the local repo or the off-site copy (the latter once remote copy is
   enabled).
2. Pick a backup and a snapshot.
3. Either restore into a new directory, which runs no hooks, or restore in
   place. An in-place restore:
   - stops the job's `stopServices`
   - runs `preRestoreScript`
   - empties the paths (unless `removeExisting = false`)
   - restores and `chown`s per `pathOwnership`
   - runs `postRestoreScript`
   - starts the services again.

Restore Immich as two jobs: `immich` (the library) first, then `immich-db`.
The library is restored without wiping it first. The `immich-db` post-restore
script loads
`/var/backup/immich-db/immich.sql` into Postgres, with the search_path fix
from Immich's docs. Afterwards, run Immich's "Generate Thumbnails" and
"Transcode Videos" jobs.

### By hand

```sh
sudo restic-local snapshots --tag memos
sudo restic-local restore latest --host homelab --tag memos --target /tmp/memos-restore
sudo restic-local mount /mnt/restic      # browse everything
sudo restic-offsite snapshots            # Josh's copy, once enabled
```

### Disaster recovery (homelab is gone)

1. Reinstall NixOS. If the pools are lost too, recreate them (`disko.nix`
   documents the layout).
2. Restore the host keys first, so agenix works again:
   ```sh
   export RESTIC_REPOSITORY='rest:http://tom:<PW>@<JOSH_WG_IP>:<PORT>/tom/'   # or the local server
   export RESTIC_PASSWORD='<REPO_PASSWORD>'
   sudo -E restic restore latest --tag host-keys --target /
   ```
3. `nixos-rebuild switch --flake .#homelab`, then run `sudo backup-restore` for
   each service. The off-site copy has `immich-db` but not the photo library.
   If the local pool is gone, the photos have to come from elsewhere, such as
   phones or another copy.

## Adding a backup

In any module imported by homelab:

```nix
custom.backups.myservice = {
  paths = [ "/var/lib/myservice" ];
  exclude = [ "/var/lib/myservice/cache" ];
  stopServices = [ "myservice.service" ];   # SQLite etc.; restarted even on failure
  preBackupScript = "";                     # e.g. a DB dump; failing aborts the backup
  postBackupScript = "";
  dependencies = [ ];                       # e.g. [ "postgresql.service" ]
  restore.pathOwnership."/var/lib/myservice" = { user = "myservice"; group = "myservice"; };
};
```

### Game servers (`/data/services/...`)

See `modules/services/minecraftserver.nix`.

- **Stop/start:** `stopServices = [ "minecraft-x.service" ];` gives a flushed,
  consistent world, with downtime only during that server's backup, around
  03:00.
- **Staying online:** use RCON instead. Send `save-off` and
  `save-all flush` in `preBackupScript`, and `save-on` in `postBackupScript`.
  The example has a commented version.
- **Different schedule:** override the generated timer:
  `services.restic.backups.minecraft-x.timerConfig = lib.mkForce { OnCalendar = "*-*-* 04,16:00"; Persistent = true; };`
