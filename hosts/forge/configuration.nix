{ modulesPath, ... }:
{
	imports = [
		(modulesPath + "/profiles/qemu-guest.nix")
		../../modules/signed-updates.nix
		../../modules/storagebox-backup.nix
		./forgejo.nix
	];

	nixpkgs.hostPlatform = "x86_64-linux";

	boot.loader.grub = {
		enable = true;
		efiSupport = true;
		efiInstallAsRemovable = true;
	};
	boot.initrd.availableKernelModules = [ "ahci" "xhci_pci" "virtio_pci" "virtio_scsi" "sd_mod" "sr_mod" ];

	environment.persistence."/nix/persist" = {
		hideMounts = true;
		directories = [
			"/var/lib/nixos"
			"/var/lib/systemd"
			"/var/lib/signed-updates"
			"/var/log"
			{ directory = "/tmp"; mode = "1777"; }
			{ directory = "/var/tmp"; mode = "1777"; }
		];
		files = [ "/etc/machine-id" ];
	};

	boot.tmp.cleanOnBoot = true;

	users.mutableUsers = false;

	networking = {
		hostName = "forge";
		useNetworkd = true;
		useDHCP = false;
		firewall = {
			enable = true;
			checkReversePath = "strict";
		};
	};

	systemd.network.networks."10-wan" = {
		matchConfig.MACAddress = "92:00:0a:c6:6d:f6";
		networkConfig.DHCP = "ipv4";
		address = [ "2a01:4f9:c015:7436::1/64" ];
		routes = [ { Gateway = "fe80::1"; } ];
	};

	services.resolved.settings.Resolve.LLMNR = "no";

	services.openssh = {
		enable = true;
		hostKeys = [
			{
				path = "/nix/persist/etc/ssh/ssh_host_ed25519_key";
				type = "ed25519";
			}
		];
		settings = {
			PasswordAuthentication = false;
			KbdInteractiveAuthentication = false;
			PermitRootLogin = "prohibit-password";
		};
	};

	users.users.root.openssh.authorizedKeys.keyFiles = [ ../../keys/forkejo-admin.pub ];

	forkejo.signedUpdates = {
		enable = false;
		signingKeys = ../../keys/infra-signers.asc;
		fingerprints = [ "036F7D224297D873A4FCE9DA299E9A450132A28C" ];
	};

	forkejo.backup = {
		enable = true;
		account = "u752571-sub1";
		host = "u752571-sub1.your-storagebox.de";
		hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICf9svRenC/PLKIL9nk6K/pxQgoiFC41wTNvoIncOxs";
		directory = "forge";
		paths = [ "/var/lib/forgejo" ];
		exclude = [
			"/var/lib/forgejo/data/tmp"
			"/var/lib/forgejo/data/repo-archive"
		];
		stopUnits = [ "forgejo.service" ];
	};

	nix.settings.experimental-features = [ "nix-command" "flakes" ];

	system.stateVersion = "26.05";
}
