{ config, lib, pkgs, ... }:
let
	cfg = config.forkejo.signedUpdates;
in
{
	options.forkejo.signedUpdates = {
		enable = lib.mkEnableOption "applying only signed commits of the infrastructure repository";
		url = lib.mkOption {
			type = lib.types.str;
			description = "Read-only URL of the infrastructure repository.";
		};
		branch = lib.mkOption {
			type = lib.types.str;
			default = "main";
		};
		host = lib.mkOption {
			type = lib.types.str;
			default = config.networking.hostName;
			description = "Name of the configuration in the flake.";
		};
		signingKeys = lib.mkOption {
			type = lib.types.path;
			description = "Armored GPG public keys whose signatures are accepted.";
		};
		fingerprints = lib.mkOption {
			type = lib.types.listOf lib.types.str;
			description = "Full fingerprints of the keys that may sign commits, primary or subkey.";
		};
		interval = lib.mkOption {
			type = lib.types.str;
			default = "15min";
		};
	};

	config = lib.mkIf cfg.enable {
		systemd.services.signed-updates = {
			description = "Apply signed commits of the infrastructure repository";
			after = [ "network-online.target" ];
			wants = [ "network-online.target" ];
			path = [ pkgs.git pkgs.gnupg pkgs.nixos-rebuild config.nix.package ];
			serviceConfig = {
				Type = "oneshot";
				StateDirectory = "signed-updates";
			};
			script = ''
				set -euo pipefail
				state=/var/lib/signed-updates
				repo=$state/repo
				export GNUPGHOME=$state/gnupg

				mkdir -p "$GNUPGHOME"
				chmod 700 "$GNUPGHOME"
				gpg --batch --quiet --import ${cfg.signingKeys}

				if [ ! -d "$repo/.git" ]; then
					git clone --quiet --no-checkout ${lib.escapeShellArg cfg.url} "$repo"
				fi
				git -C "$repo" fetch --quiet origin ${lib.escapeShellArg cfg.branch}
				new=$(git -C "$repo" rev-parse FETCH_HEAD)
				applied=$(cat "$state/applied" 2>/dev/null || true)
				if [ "$new" = "$applied" ]; then
					exit 0
				fi

				status=$(git -C "$repo" log -1 --format=%G? "$new")
				signer=$(git -C "$repo" log -1 --format=%GF "$new")
				case "$status" in
					G|U) ;;
					*) echo "refusing $new: signature status $status"; exit 1 ;;
				esac
				case " ${lib.concatStringsSep " " cfg.fingerprints} " in
					*" $signer "*) ;;
					*) echo "refusing $new: signed by $signer"; exit 1 ;;
				esac
				if [ -n "$applied" ] && ! git -C "$repo" merge-base --is-ancestor "$applied" "$new"; then
					echo "refusing $new: not a descendant of $applied"
					exit 1
				fi

				git -C "$repo" checkout --quiet --force --detach "$new"
				nixos-rebuild switch --flake "$repo#${cfg.host}"
				echo "$new" > "$state/applied"
			'';
		};

		systemd.timers.signed-updates = {
			wantedBy = [ "timers.target" ];
			timerConfig = {
				OnBootSec = "5min";
				OnUnitActiveSec = cfg.interval;
			};
		};
	};
}
