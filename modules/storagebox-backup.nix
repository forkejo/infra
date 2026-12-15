{ config, lib, pkgs, ... }:
let
	cfg = config.forkejo.backup;
	name = config.networking.hostName;
	secrets = "/nix/persist/secrets";
	passwordFile = "${secrets}/restic-password";
	sshKey = "${secrets}/storagebox_ed25519";
	repository = {
		repository = "sftp://${cfg.account}@${cfg.host}:23/${cfg.directory}";
		inherit passwordFile;
		extraOptions = [
			"sftp.args='-i ${sshKey} -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o ServerAliveInterval=60 -o ServerAliveCountMax=10'"
		];
	};
	resticUnits = [ "restic-backups-${name}" "restic-backups-${name}-prune" ];
	lock = "/run/backup-${name}.lock";
	systemctl = "${config.systemd.package}/bin/systemctl";
in
{
	options.forkejo.backup = {
		enable = lib.mkEnableOption "encrypted backups to a Hetzner Storage Box with restic";
		account = lib.mkOption {
			type = lib.types.str;
			example = "u123456-sub1";
			description = "Storage Box sub-account that owns the repository.";
		};
		host = lib.mkOption {
			type = lib.types.str;
			example = "u123456-sub1.your-storagebox.de";
		};
		hostKey = lib.mkOption {
			type = lib.types.str;
			description = "Public SSH host key of the Storage Box on port 23.";
		};
		directory = lib.mkOption {
			type = lib.types.str;
			default = name;
			description = "Repository directory, relative to the account's home.";
		};
		paths = lib.mkOption {
			type = lib.types.listOf lib.types.str;
		};
		exclude = lib.mkOption {
			type = lib.types.listOf lib.types.str;
			default = [ ];
		};
		stopUnits = lib.mkOption {
			type = lib.types.listOf lib.types.str;
			default = [ ];
			description = "Units stopped while the backup reads the files, so that it sees a consistent state.";
		};
	};

	config = lib.mkIf cfg.enable {
		systemd.services = {
			storagebox-key = {
				description = "Generate the SSH key for the Storage Box";
				unitConfig.ConditionPathExists = "!${sshKey}";
				path = [ pkgs.openssh ];
				serviceConfig = {
					Type = "oneshot";
					UMask = "0077";
				};
				script = ''
					mkdir -p ${secrets}
					rm -f ${sshKey}.new ${sshKey}.new.pub
					ssh-keygen -q -t ed25519 -N "" -C "backup@${name}" -f ${sshKey}.new
					mv ${sshKey}.new.pub ${sshKey}.pub
					mv ${sshKey}.new ${sshKey}
				'';
				wantedBy = [ "multi-user.target" ];
			};
		} // lib.genAttrs resticUnits (_: {
			requires = [ "storagebox-key.service" ];
			after = [ "storagebox-key.service" ];
			unitConfig.AssertPathExists = passwordFile;
		}) // {
			"restic-backups-${name}".after = cfg.stopUnits;
		} // lib.genAttrs (map (lib.removeSuffix ".service") cfg.stopUnits) (_: {
			unitConfig.ConditionPathExists = "!${lock}";
		});

		programs.ssh.knownHosts.storagebox = {
			hostNames = [ "[${cfg.host}]:23" ];
			publicKey = cfg.hostKey;
		};

		services.restic.backups = {
			${name} = repository // {
				inherit (cfg) paths exclude;
				initialize = true;
				backupPrepareCommand = lib.mkIf (cfg.stopUnits != [ ]) ''
					touch ${lock}
					${systemctl} stop ${lib.escapeShellArgs cfg.stopUnits}
				'';
				backupCleanupCommand = lib.mkIf (cfg.stopUnits != [ ]) ''
					rm -f ${lock}
					${systemctl} start --no-block ${lib.escapeShellArgs cfg.stopUnits}
				'';
				timerConfig = {
					OnCalendar = "*-*-* 03:30:00 UTC";
					RandomizedDelaySec = "30min";
					Persistent = true;
				};
			};
			"${name}-prune" = repository // {
				pruneOpts = [
					"--keep-daily 7"
					"--keep-weekly 5"
					"--keep-monthly 12"
					"--retry-lock 2h"
				];
				runCheck = true;
				checkOpts = [
					"--read-data-subset 5%%"
					"--retry-lock 2h"
				];
				timerConfig = {
					OnCalendar = "Sun *-*-* 05:30:00 UTC";
					RandomizedDelaySec = "30min";
				};
			};
		};

		environment.persistence."/nix/persist".directories = map (unit: {
			directory = "/var/cache/${unit}";
			mode = "0700";
		}) resticUnits;
	};
}
