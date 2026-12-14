# Describes homelab's existing disks (written from the live system, Dec 2026).
#
# The disks were set up by hand before this file existed, so NEVER run disko's
# format/destroy modes against this machine. Here disko only generates
# fileSystems; new datasets are created by hand with `zfs create` (see
# docs/backups.md) and then recorded here.
#
#   sdc  Samsung 850 EVO 250G   ESP + ext4 root
#   sdb+sde  2x 14T mirror      homelab-zpool-1  (media, services, backups)
#
# The old 2x 1T mirror (homelab-zpool) was retired in Dec 2026 after its data
# was migrated to homelab-zpool-1.
#
# Partitions are pinned by their existing PARTUUIDs because they have no GPT
# partition labels (disko's default device path). The zpool members use ZFS's
# whole-disk layout (data partition + 8M reserved part9); disko would only
# create the data partition if it ever formatted them.
{ inputs, ... }:
let
  # Shared by both pools (homelab-zpool-1's were received via zfs send)
  rootFsOptions = {
    compression = "lz4";
    mountpoint = "none";
    xattr = "sa";
    acltype = "posixacl";
    atime = "off";
  };

  # Data pools must not block boot if a pool fails to import
  mountOptions = [
    "defaults"
    "nofail"
  ];

  zfsMember = pool: uuid: {
    type = "gpt";
    partitions.zfs = {
      inherit uuid;
      size = "100%";
      content = {
        type = "zfs";
        inherit pool;
      };
    };
  };
in
{
  imports = [ inputs.disko.nixosModules.default ];

  # Every mounted dataset below gets a fileSystems entry (zfsutil), so
  # systemd mounts them. zfs-mount.service (`zfs mount -a`) would mount the
  # same datasets in parallel at boot, and whichever loses fails with
  # "dataset is busy". Datasets added here are mounted by their entries; a
  # dataset created outside this file won't be mounted automatically.
  systemd.services.zfs-mount.enable = false;

  disko.devices = {
    disk = {
      root = {
        type = "disk";
        device = "/dev/disk/by-id/ata-Samsung_SSD_850_EVO_250GB_S2R6NX1J421994D";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              uuid = "c796d851-fc7b-4f02-96bd-4782a0f77ca1";
              size = "512M";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                extraArgs = [
                  "-n"
                  "homelaboot"
                ];
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              uuid = "b500b65c-f0c3-49ae-8830-59f9fe6db330";
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                extraArgs = [
                  "-L"
                  "homelab-nixos"
                ];
                mountpoint = "/";
              };
            };
          };
        };
      };

      zpool-1-a = {
        type = "disk";
        device = "/dev/disk/by-id/ata-MB014000GWTFF_51E0A0DCFDBG";
        content = zfsMember "homelab-zpool-1" "85e6d7a8-3709-1240-956f-161d209ce220";
      };
      zpool-1-b = {
        type = "disk";
        device = "/dev/disk/by-id/ata-MB014000GWTFF_71A0A1EZFDBG";
        content = zfsMember "homelab-zpool-1" "4cf3ee63-cee2-0148-a96c-ab05c0e53dfb";
      };
    };

    zpool = {
      homelab-zpool-1 = {
        type = "zpool";
        mode = "mirror";
        options.ashift = "12";
        inherit rootFsOptions;
        datasets = {
          "data".type = "zfs_fs";
          "data/media" = {
            type = "zfs_fs";
            mountpoint = "/data/media";
            options.recordsize = "1M";
            inherit mountOptions;
          };

          # Restic REST server (modules/services/backups). Repo files are
          # already compressed + encrypted; big records suit restic packs.
          "data/backups" = {
            type = "zfs_fs";
            mountpoint = "/data/backups";
            options = {
              compression = "zstd";
              recordsize = "1M";
            };
            inherit mountOptions;
          };
          # My repo. Quotas include snapshots.
          "data/backups/homelab" = {
            type = "zfs_fs";
            mountpoint = "/data/backups/homelab";
            options.quota = "1T";
            inherit mountOptions;
          };
          # Friend's off-site repo
          "data/backups/josh" = {
            type = "zfs_fs";
            mountpoint = "/data/backups/josh";
            options.quota = "250G";
            inherit mountOptions;
          };

          # Game servers and other service data; each one is a plain folder
          # (e.g. /data/services/valheim) unless it needs its own tuning.
          "services" = {
            type = "zfs_fs";
            mountpoint = "/data/services";
            options.compression = "zstd";
            inherit mountOptions;
          };
          "services/minecraft" = {
            type = "zfs_fs";
            mountpoint = "/data/services/minecraft";
            options.recordsize = "16K";
            inherit mountOptions;
          };
        };
      };
    };
  };
}
