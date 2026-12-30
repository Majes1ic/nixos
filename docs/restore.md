# Restoring from backups

How to get data back from the homelab restic backups. For how the backups are
set up, see [backups.md](backups.md).

Everything here runs **on homelab, as root** (`sudo`). Every service is its own
backup job, tagged with its name (`memos`, `jellyfin`, `unifi`...).

## Which method?

| I want to... | Use |
|---|---|
| Roll a whole service back to an earlier day | [1. Restore a whole service](#1-restore-a-whole-service) |
| Get back one file or folder, or look before touching anything | [2. Restore single files](#2-restore-single-files) |
| Browse old backups like normal folders | [3. Browse with mount](#3-browse-with-mount) |
| Recover after homelab or its disks died | [4. Disaster recovery](#4-disaster-recovery) |

### Before you start

See which backups exist:

```sh
backup-snapshots                         # every job, grouped by tag
sudo restic-local snapshots --tag memos  # one job, with snapshot IDs and dates
```

Retention keeps 7 daily, 4 weekly, 6 monthly and 3 yearly snapshots per job.
Backups run around 03:00 to 04:00, so "latest" is from last night. Anything
changed since then is not in it.

## 1. Restore a whole service

This is what you used for memos. It replaces the service's data with a backup.

First save the current state, in case the rollback turns out to be a mistake:

```sh
sudo systemctl start restic-backups-memos
sudo restic-local snapshots --tag memos   # note the ID you want
```

After that, `latest` is the state you are replacing, so paste an older ID below.

```sh
sudo backup-restore
```

It asks:

1. **Backup to restore:** the job name, e.g. `memos`.
2. **Snapshot ID:** press Enter for the latest, or paste an ID from the list
   to go further back.
3. **Restore into a separate directory instead?** Answer `n` for a real
   restore. Answer `y` to only unpack it somewhere to look at (no services are
   touched, see [section 2](#2-restore-single-files)).
4. **Continue?** It shows the paths it will overwrite. `y` to go ahead.

What it does, in order:

1. Stops the service.
2. Deletes the current data in those paths (except for jobs noted below).
3. Restores the snapshot and checks it (`--verify`).
4. Fixes file ownership, and runs any extra restore step the job has.
5. Starts the service again.

Then check it:

```sh
systemctl status memos            # use the unit name from the table below
journalctl -u memos -e
```

and open the web UI to make sure the data looks right.

> If it fails halfway, the service may be left stopped with partial data. Run
> `sudo backup-restore` again for the same snapshot, then start the service by
> hand if needed.

## 2. Restore single files

Use this when you only lost one note, one file, or one setting, and don't want
to roll back the whole service.

**Find the file:**

```sh
sudo restic-local find --tag memos 'memos_prod.db'      # which snapshots contain it
sudo restic-local ls latest --host homelab --tag memos  # list everything in the latest one
```

**Unpack it to a temporary folder** (nothing live is touched):

```sh
sudo restic-local restore latest --host homelab --tag memos \
  --include /var/lib/memos/memos_prod.db \
  --target /tmp/restore-memos
```

Leave out `--include` to unpack the whole job. Replace `latest` with a snapshot
ID for an older version. The file ends up at its full original path inside the
target, e.g. `/tmp/restore-memos/var/lib/memos/memos_prod.db`.

For a single small file you can also print it directly:

```sh
sudo restic-local dump latest --host homelab --tag radicale /var/lib/radicale/some/file.ics > file.ics
```

**Put it back:**

```sh
sudo systemctl stop memos
sudo cp -a /tmp/restore-memos/var/lib/memos/memos_prod.db /var/lib/memos/
sudo chown memos:memos /var/lib/memos/memos_prod.db   # match the other files in the folder (ls -l)
sudo systemctl start memos
sudo rm -r /tmp/restore-memos
```

Stop the service first for anything with a database (most of them use SQLite),
otherwise it can overwrite or corrupt the file you just put back.

## 3. Browse with mount

Opens every backup as read-only folders, handy for "which day did this file
still exist?".

```sh
sudo mkdir -p /mnt/restic
sudo restic-local mount /mnt/restic      # keeps running; use a second terminal
```

In the second terminal:

```sh
sudo ls /mnt/restic/tags/memos/                       # one folder per snapshot, by date
sudo ls /mnt/restic/tags/memos/latest/var/lib/memos/
```

Copy out what you need with `cp`, then press Ctrl+C in the first terminal to
unmount. Put files back the same way as in [section 2](#2-restore-single-files).

## Per-service notes

| Job | Service unit | Notes |
|---|---|---|
| memos | `memos` | Removed from the config on 2026-12-30. Old snapshots remain, so add the module back before restoring. |
| trilium | `trilium-server` | Removed from the config on 2026-12-30. Old snapshots remain, so add the module back before restoring. |
| jellyfin | `jellyfin` | Users, watch history, settings. Artwork isn't backed up; Jellyfin re-downloads it. |
| unifi | `unifi` | Only `/var/lib/unifi/data`. The UniFi UI's own backups (Settings → System → Backups) also work and are often simpler. |
| immich | `immich-server` | The photo library. **Not wiped** before restoring, files are only added or overwritten. Local only, never off-site. |
| immich-db | `immich-server` | Albums, faces, metadata. Restoring loads the database dump into Postgres automatically. |
| calibre-web | `calibre-web` | App database only, not the books. |
| filebrowser | `filebrowser` | Also includes the files in `/data/srv/caddyfileserver`. |
| qbittorrent-nox | `qbittorrent-nox` | Settings and torrent list, not the downloads. |
| radarr, sonarr | same names | |
| slskd | `slskd` | Settings and transfer history, not the downloads. |
| navidrome | `navidrome` | Users, playlists, play counts. The artwork cache is rebuilt. |
| beets | none | Library database and import log in `~tom/.config/beets`, not the music. |
| prowlarr, seerr, uptime-kuma | `prowlarr`, `seerr`, `uptime-kuma` | Data is in `/var/lib/private/...`; no ownership fix needed. |
| radicale | `radicale` | Not stopped during backup or restore. Stop it by hand first if you can. |
| valheim | `valheim` | World saves only. |
| libvirt | `libvirtd` | VM definitions and networks. **VM disk images are not backed up, and an in-place restore deletes them**, so always restore into a separate directory if there are any. |
| nix-serve | `nix-serve` | The binary cache signing key. Not wiped. |
| host-keys | none | SSH host key, WireGuard keys, and `/var/lib/nixos` (user/group IDs). Not wiped. Only needed for disaster recovery; restoring it changes the machine's SSH identity. |

**Immich needs two restores, in this order:**

1. `sudo backup-restore` → `immich` (the library)
2. `sudo backup-restore` → `immich-db` (the database)
3. In Immich: Administration → Jobs → run **Generate Thumbnails** and
   **Transcode Videos** (thumbnails and encoded videos aren't backed up).

**Not backed up at all:** the rest of `/data/media` (films, shows, music),
Minecraft worlds (`/data/services/minecraft`, `/data/media/minecraft_backups*`),
caches, Caddy certificates (re-issued automatically), Redis, and home
directories.

## 4. Disaster recovery

For when homelab's system disk died, or the machine is being rebuilt.

**You need:**

- The **restic repository password** (REPO_PASSWORD), from your password
  manager. Without it the backups can't be opened.
- This repo (`github.com/Majes1ic/nixos`).

### If the data pool (`homelab-zpool-1`) survived

The repo is just files on the pool, so the installer can read it directly
without the REST server. This path has not been rehearsed end to end.

1. Unplug the dead SSD (its partition IDs would clash), fit the new one, and
   boot the installer USB (`nix build .#installer`) in UEFI mode.
2. Partition the new SSD with the partition IDs from
   `hosts/homelab/disko.nix`, so the config needs no edits. **This erases
   `$DISK`**, so check it isn't a pool disk:
   ```sh
   lsblk -o NAME,MODEL,SERIAL,SIZE
   DISK=/dev/disk/by-id/ata-NEW_SSD
   sgdisk --zap-all $DISK
   sgdisk -n1:1M:+512M -t1:EF00 -u1:c796d851-fc7b-4f02-96bd-4782a0f77ca1 \
          -n2:0:0      -t2:8300 -u2:b500b65c-f0c3-49ae-8830-59f9fe6db330 $DISK
   udevadm settle
   mkfs.vfat -F32 -n homelaboot $DISK-part1
   mkfs.ext4 -L homelab-nixos $DISK-part2
   mount $DISK-part2 /mnt
   mkdir -p /mnt/boot
   mount -o umask=0077 $DISK-part1 /mnt/boot
   ```
3. Import the pool under `/mnt`, and snapshot the repo so nothing below can
   damage it:
   ```sh
   zpool import -f -d /dev/disk/by-id -R /mnt homelab-zpool-1
   ls /mnt/data/backups/homelab      # config, data, index, keys, snapshots...
   zfs snapshot homelab-zpool-1/data/backups/homelab@before-rebuild
   ```
4. Restore the host keys before installing. They decrypt every agenix secret,
   including the login password. It asks for the repository password:
   ```sh
   nix shell nixpkgs#restic -c \
     restic -r /mnt/data/backups/homelab --no-lock restore latest \
     --host homelab --tag host-keys --target /mnt
   ```
   Then check that the key matches the `homelab` line in `secrets/secrets.nix`,
   and that the ID maps are there:
   ```sh
   ssh-keygen -y -f /mnt/etc/ssh/ssh_host_ed25519_key
   ls /mnt/var/lib/nixos             # uid-map, gid-map...
   ```
   NixOS reuses the IDs in those maps, so files on the pool keep their owners.
   Snapshots from before `/var/lib/nixos` was added (Dec 2026) don't have them.
5. Install, then export the pool. Without the export homelab boots without
   `/data`, because the config never force-imports it (fix:
   `sudo zpool import -f homelab-zpool-1`, then reboot).
   ```sh
   nixos-install --flake github:Majes1ic/nixos#homelab --no-root-passwd
   cd / && zpool export homelab-zpool-1 && reboot
   ```
6. Straight after the first boot, pause the backups. Otherwise the 03:00 run
   backs up empty services and `latest` becomes an empty snapshot. Repeat this
   if you reboot or switch before you've finished:
   ```sh
   sudo systemctl stop 'restic-backups-*.timer' restic-maintenance.timer
   ```
7. Restore each service with `sudo backup-restore` as in
   [section 1](#1-restore-a-whole-service), without the save-first step. Skip
   `immich` and `valheim` (their files are still on the pool) and `host-keys`
   (already done), but do restore `immich-db`.
8. Reboot, which starts everything and turns the timers back on. Check
   `systemctl --failed` and each site, then run `backup-all`. After a few good
   nights:
   ```sh
   sudo zfs destroy homelab-zpool-1/data/backups/homelab@before-rebuild
   ```

On different hardware, also check the network interface name (`enp34s0`) in
`hosts/homelab/`, since the firewall only opens ports on that interface.

### If the pool is gone too

Use the off-site copy on Josh's server. **This is not set up yet**
(`remoteCopy.enable = false`), so until it is there is no copy outside
homelab. Once it is, the steps are the same as above, except that you create a
new pool instead of importing it (layout in `hosts/homelab/disko.nix`), restore
`valheim` too, and step 4 uses the off-site URL (keep it in your password manager too):

```sh
export RESTIC_REPOSITORY='rest:http://tom:<PW>@<JOSH_WG_IP>:<PORT>/tom/'
restic restore latest --host homelab --tag host-keys --target /mnt
```

You need the wg-discord tunnel up to reach it. The off-site copy has
`immich-db` but not the photo library, so photos would have to come from
phones or another copy.

## Last resort: the repo itself is damaged

The backup repo dataset has ZFS snapshots for 14 days. Each is a full,
read-only copy of the repo you can restore from directly:

```sh
zfs list -t snapshot -r homelab-zpool-1/data/backups/homelab
sudo restic -r /data/backups/homelab/.zfs/snapshot/<SNAPSHOT_NAME> \
  --password-file /run/agenix/resticPassword --no-lock snapshots
```

Then use `restore` with the same `-r ... --password-file ... --no-lock`
options, into a `--target` folder.
