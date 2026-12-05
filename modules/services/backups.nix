# Restic backups, modelled on josh-nixos modules/nixos/system/backups/.
#
# - `custom.backups.<name>` (set in service modules) becomes a
#   `restic-backups-<name>` job tagged <name>, pushed to the local REST server.
# - The REST server stores my repo and the friend's off-site repo under
#   /data/backups (ZFS datasets in hosts/homelab/disko.nix). It listens on all
#   interfaces; the firewall only opens it on wg-discord.
# - restic-maintenance forgets/prunes/checks the local repo every night.
# - restic-remote-copy (template, off by default) copies snapshots to the
#   friend's server.
#
# See docs/backups.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkOption
    mkEnableOption
    types
    mkIf
    mkMerge
    mkForce
    mapAttrs
    mapAttrs'
    mapAttrsToList
    nameValuePair
    attrNames
    concatStrings
    concatStringsSep
    optional
    optionalString
    escapeShellArg
    escapeShellArgs
    getExe
    ;

  cfg = config.custom.services.backups;
  backups = config.custom.backups;
  inherit (config.age) secrets;

  port = 8000;
  dataDir = "/data/backups";
  cacheDir = "/var/cache/restic";
  restic = getExe pkgs.restic;
  systemctl = "${config.systemd.package}/bin/systemctl";

  pruneOpts = "--group-by host,tags --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --keep-yearly 3";
  backupUnits = map (name: "restic-backups-${name}.service") (attrNames backups);
  # Repeated --tag flags select snapshots with ANY of the tags
  offsiteTags = lib.concatMapStringsSep " " (name: "--tag ${name}") (
    attrNames (lib.filterAttrs (_: b: b.offsite) backups)
  );
  serverUnits = optional cfg.server.enable "restic-rest-server.socket";

  localEnv = {
    RESTIC_CACHE_DIR = cacheDir;
    RESTIC_PASSWORD_FILE = secrets.resticPassword.path;
    RESTIC_REPOSITORY_FILE = secrets.resticRepository.path;
  };
  remoteEnv = localEnv // {
    RESTIC_REPOSITORY_FILE = secrets.resticRemoteRepository.path;
  };

  # restic exits 10 only when the repo doesn't exist, so a network error never
  # triggers an init.
  initScript = args: ''
    ${restic} cat config --no-lock >/dev/null && exit 0 || status=$?
    if [ "$status" -ne 10 ]; then exit "$status"; fi
    ${restic} init ${args}
  '';

  ##### Uptime Kuma push monitor #####
  notify = cfg.uptimeKumaPushUrl != null;
  onFailure = optional notify "backup-notify-failure@%n.service";
  kumaPush = status: msg: ''
    ${getExe pkgs.curl} -fsS -m 10 -G -o /dev/null \
      --data-urlencode "status=${status}" --data-urlencode "msg=${msg}" --data-urlencode "ping=" \
      ${escapeShellArg (toString cfg.uptimeKumaPushUrl)} || echo "Uptime Kuma push failed" >&2
  '';
  # After a successful maintenance/copy: "up" only if no restic unit is failed
  pushStatus = pkgs.writeShellScript "backup-push-status" ''
    failed=$(${systemctl} list-units --state=failed --plain --no-legend 'restic-*' | ${pkgs.gawk}/bin/awk '{printf "%s ", $1}')
    if [ -n "$failed" ]; then
      ${kumaPush "down" "failed: $failed"}
    else
      ${kumaPush "up" "OK"}
    fi
  '';

  ##### Per-job hooks: stop services, run user scripts, start them again #####
  stoppedFile = name: "/run/restic-backups-${name}/stopped-units";

  prepareScript =
    name: b:
    pkgs.writeShellScript "restic-backups-${name}-prepare" ''
      set -euo pipefail
      : > ${stoppedFile name}
      for unit in ${escapeShellArgs b.stopServices}; do
        if ${systemctl} is-active --quiet "$unit"; then
          echo "$unit" >> ${stoppedFile name}
          ${systemctl} stop "$unit"
        fi
      done
      ${b.preBackupScript}
    '';

  # Runs even if the backup failed; always restarts what it stopped
  cleanupScript =
    name: b:
    pkgs.writeShellScript "restic-backups-${name}-cleanup" ''
      rc=0
      (
        set -euo pipefail
        ${b.postBackupScript}
      ) || rc=1
      if [ -f ${stoppedFile name} ]; then
        while read -r unit; do ${systemctl} start "$unit" || rc=1; done < ${stoppedFile name}
      fi
      exit "$rc"
    '';

  ##### Admin tools #####
  mkWrapper =
    name: env:
    pkgs.writeShellScriptBin name ''
      [ "$(id -u)" -eq 0 ] || { echo "${name}: run as root" >&2; exit 1; }
      ${concatStrings (mapAttrsToList (k: v: "export ${k}=${escapeShellArg v}\n") env)}
      exec ${restic} "$@"
    '';

  # Each case sets the job's paths/units and defines its hooks; the restore
  # flow after the case statement is shared.
  restoreCase = name: b: ''
    ${escapeShellArg name})
      paths=(${escapeShellArgs b.paths})
      units=(${escapeShellArgs b.stopServices})
      remove_existing=${lib.boolToString b.restore.removeExisting}
      pre_restore() {
        :
        ${b.restore.preRestoreScript}
      }
      post_restore() {
        :
        ${concatStrings (
          mapAttrsToList (path: own: ''
            chown -R ${escapeShellArg "${toString own.user}:${toString own.group}"} ${escapeShellArg path}
          '') b.restore.pathOwnership
        )}
        ${b.restore.postRestoreScript}
      }
      ;;
  '';

  restoreScript = pkgs.writeShellApplication {
    name = "backup-restore";
    runtimeInputs = with pkgs; [
      restic
      coreutils
      findutils
      gnused
      util-linux
      config.systemd.package
    ];
    # Hooks are free-form bash from service modules
    checkPhase = "";
    text = ''
      [ "$(id -u)" -eq 0 ] || { echo "backup-restore: run as root" >&2; exit 1; }
      ${concatStrings (mapAttrsToList (k: v: "export ${k}=${escapeShellArg v}\n") localEnv)}
      ${optionalString cfg.remoteCopy.enable ''
        read -r -p "Restore from the [l]ocal repo or the [o]ff-site copy? (L/o): " repo
        if [[ "$repo" =~ ^[Oo]$ ]]; then export RESTIC_REPOSITORY_FILE=${secrets.resticRemoteRepository.path}; fi
      ''}

      echo "Backups: ${concatStringsSep " " (attrNames backups)}"
      read -r -p "Backup to restore: " name
      case "$name" in
      ${concatStrings (mapAttrsToList restoreCase backups)}
      *) echo "Unknown backup '$name'" >&2; exit 1 ;;
      esac

      filter=(--host ${config.networking.hostName} --tag "$name" --no-lock)
      restic snapshots --compact "''${filter[@]}"
      read -r -p "Snapshot ID (empty = latest): " snapshot
      snapshot="''${snapshot:-latest}"

      read -r -p "Restore into a separate directory instead of in place? Hooks won't run. (y/N): " reply
      if [[ "$reply" =~ ^[Yy]$ ]]; then
        read -r -p "Absolute path of a NEW directory: " target
        [[ "$target" == /* && ! -e "$target" ]] || { echo "Must be absolute and not exist" >&2; exit 1; }
        mkdir -p "$target"
        restic restore "$snapshot" "''${filter[@]}" --verify --target "$target"
        echo "Restored under $target"
        exit 0
      fi

      echo "This overwrites:"; printf '  %s\n' "''${paths[@]}"
      [ "$remove_existing" = true ] && echo "Their current contents are DELETED first."
      read -r -p "Continue? (y/N): " reply
      [[ "$reply" =~ ^[Yy]$ ]] || { echo "Aborting"; exit 1; }

      running=()
      for unit in "''${units[@]}"; do
        if systemctl is-active --quiet "$unit"; then running+=("$unit"); fi
        systemctl stop "$unit"
      done
      pre_restore
      if [ "$remove_existing" = true ]; then
        for path in "''${paths[@]}"; do
          if [ -d "$path" ]; then find "$path" -mindepth 1 -delete; else rm -f "$path"; fi
        done
      fi
      restic restore "$snapshot" "''${filter[@]}" --verify --target /
      post_restore
      for unit in "''${running[@]}"; do systemctl start "$unit"; done
      echo "Restored '$name'."
    '';
  };
in
{
  options.custom.backups = mkOption {
    default = { };
    description = "Restic backup jobs; each becomes restic-backups-<name>, tagged <name>.";
    type = types.attrsOf (
      types.submodule {
        options = {
          paths = mkOption { type = types.listOf types.str; };
          exclude = mkOption {
            type = types.listOf types.str;
            default = [ ];
          };
          offsite = mkOption {
            type = types.bool;
            default = true;
            description = "Include this job's snapshots in restic-remote-copy.";
          };
          stopServices = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = ''
              Units stopped during the backup and restore (SQLite, game worlds).
              Only those that were running are started again, also on failure.
            '';
          };
          dependencies = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Units the job Requires= and runs After=, e.g. postgresql.service.";
          };
          preBackupScript = mkOption {
            type = types.lines;
            default = "";
            description = "Run as root before the backup; failing aborts it.";
          };
          postBackupScript = mkOption {
            type = types.lines;
            default = "";
            description = "Run as root after the backup, even if it failed.";
          };
          restore = {
            pathOwnership = mkOption {
              type = types.attrsOf (
                types.submodule {
                  options.user = mkOption { type = types.str; };
                  options.group = mkOption { type = types.str; };
                }
              );
              default = { };
              description = ''
                chown -R after a restore, for services whose UID/GID may differ
                on a reinstall. Not needed for DynamicUser services.
              '';
            };
            removeExisting = mkOption {
              type = types.bool;
              default = true;
              description = "Empty the paths before an in-place restore.";
            };
            preRestoreScript = mkOption {
              type = types.lines;
              default = "";
            };
            postRestoreScript = mkOption {
              type = types.lines;
              default = "";
              description = "Run after an in-place restore, e.g. to load a database dump.";
            };
          };
        };
      }
    );
  };

  options.custom.services.backups = {
    server.enable = mkEnableOption "the restic REST server on ${dataDir}";
    remoteCopy.enable = mkEnableOption "the nightly copy to the friend's REST server";
    uptimeKumaPushUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        Uptime Kuma push monitor URL without the `?status=...` query. Failed
        units push down; successful maintenance/copy pushes up.
      '';
    };
  };

  config = mkMerge [
    ##### Client #####
    {
      age.secrets = {
        resticPassword.file = ../../secrets/resticPassword.age;
        resticRepository.file = ../../secrets/resticRepository.age;
        resticRemoteRepository = mkIf cfg.remoteCopy.enable {
          file = ../../secrets/resticRemoteRepository.age;
        };
      };

      services.restic.backups = mapAttrs (name: b: {
        initialize = false; # done once by restic-repo-init
        passwordFile = secrets.resticPassword.path;
        repositoryFile = secrets.resticRepository.path;
        inherit (b) paths exclude;
        extraBackupArgs = [
          "--tag ${name}"
          "--exclude-caches"
        ];
        timerConfig = {
          OnCalendar = "*-*-* 03:00:00";
          Persistent = true;
          RandomizedDelaySec = "1h";
        };
        backupPrepareCommand = "${prepareScript name b}";
        backupCleanupCommand = "${cleanupScript name b}";
        createWrapper = false;
      }) backups;

      systemd.services = mkMerge [
        (mapAttrs' (
          name: b:
          nameValuePair "restic-backups-${name}" {
            requires = [ "restic-repo-init.service" ] ++ serverUnits ++ b.dependencies;
            after = [ "restic-repo-init.service" ] ++ serverUnits ++ b.dependencies;
            inherit onFailure;
            # One cache shared by all jobs
            environment.RESTIC_CACHE_DIR = mkForce cacheDir;
            serviceConfig.CacheDirectory = mkForce "restic";
          }
        ) backups)
        {
          restic-repo-init = {
            requires = serverUnits;
            after = serverUnits;
            environment = localEnv;
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            script = initScript "";
          };

          restic-maintenance = {
            requires = serverUnits;
            after = serverUnits ++ backupUnits;
            restartIfChanged = false;
            environment = localEnv;
            inherit onFailure;
            startAt = "*-*-* 05:00:00";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = [
                "${restic} unlock" # stale locks only
                "${restic} forget --prune --retry-lock 5m ${pruneOpts}"
                "${restic} check --read-data-subset=500M --retry-lock 5m"
              ];
              ExecStartPost = mkIf notify "${pushStatus}";
            };
          };
        }
        (mkIf notify {
          "backup-notify-failure@" = {
            serviceConfig.Type = "oneshot";
            scriptArgs = "%i";
            script = kumaPush "down" "$1 failed";
          };
        })
      ];

      systemd.tmpfiles.rules = [ "d ${cacheDir} 0700 root root - -" ];

      environment.systemPackages = [
        restoreScript
        (mkWrapper "restic-local" localEnv)
      ];

      programs.zsh.shellAliases = {
        backup-all = "sudo systemctl start --no-block ${concatStringsSep " " backupUnits}";
        backup-snapshots = "sudo restic-local snapshots --compact --group-by tags";
        backup-logs = "journalctl -u 'restic-*' -e";
      };
    }

    ##### Off-site copy (template until the friend's details exist) #####
    (mkIf cfg.remoteCopy.enable {
      systemd.services = {
        restic-remote-copy = {
          wants = [ "network-online.target" ];
          requires = serverUnits;
          after = [
            "network-online.target"
            "wg-quick-wg-discord.service"
            "restic-maintenance.service"
          ]
          ++ serverUnits;
          restartIfChanged = false;
          environment = remoteEnv // {
            RESTIC_FROM_REPOSITORY_FILE = secrets.resticRepository.path;
            RESTIC_FROM_PASSWORD_FILE = secrets.resticPassword.path;
          };
          inherit onFailure;
          startAt = "*-*-* 05:30:00";
          # Same chunker params as the local repo so deduplication carries over
          preStart = initScript "--copy-chunker-params";
          serviceConfig = {
            Type = "oneshot";
            # Only jobs with offsite = true (e.g. not the Immich library)
            ExecStart = "${restic} copy --retry-lock 5m ${offsiteTags}";
            ExecStartPost = mkIf notify "${pushStatus}";
          };
        };

        restic-remote-maintenance = {
          wants = [ "network-online.target" ];
          after = [
            "network-online.target"
            "wg-quick-wg-discord.service"
            "restic-remote-copy.service"
          ];
          restartIfChanged = false;
          environment = remoteEnv;
          inherit onFailure;
          startAt = "Sun *-*-* 07:00:00";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = [
              "${restic} unlock"
              "${restic} forget --prune --retry-lock 5m ${pruneOpts}"
              "${restic} check --read-data-subset=2G --retry-lock 5m"
            ];
          };
        };
      };

      environment.systemPackages = [ (mkWrapper "restic-offsite" remoteEnv) ];
    })

    ##### REST server #####
    (mkIf cfg.server.enable {
      # `user:bcrypt` lines for homelab and josh
      age.secrets.resticHtpasswd = {
        file = ../../secrets/resticHtpasswd.age;
        owner = "restic";
        group = "restic";
      };

      services.restic.server = {
        enable = true;
        inherit dataDir;
        listenAddress = toString port; # all interfaces; see firewall below
        privateRepos = true; # user X can only access /X/
        htpasswd-file = secrets.resticHtpasswd.path;
      };

      # Don't write repos onto the root disk if the datasets aren't mounted
      systemd.services.restic-rest-server.unitConfig.RequiresMountsFor = [
        "${dataDir}/homelab"
        "${dataDir}/josh"
      ];

      systemd.tmpfiles.rules = [
        "d ${dataDir} 0750 restic restic - -"
        "d ${dataDir}/homelab 0700 restic restic - -"
        "d ${dataDir}/josh 0700 restic restic - -"
      ];

      # Only reachable from localhost and wg-discord. Not proxied by Caddy.
      networking.firewall.interfaces.wg-discord.allowedTCPPorts = [ port ];

      # Snapshots only root here can delete, so a compromised client can't
      # erase its history through the REST server.
      services.sanoid = {
        enable = true;
        datasets = {
          "homelab-zpool-1/data/backups/homelab" = {
            daily = 14;
            hourly = 0;
            monthly = 0;
            yearly = 0;
          };
          "homelab-zpool-1/data/backups/josh" = {
            daily = 30;
            hourly = 0;
            monthly = 0;
            yearly = 0;
          };
        };
      };
    })
  ];
}
