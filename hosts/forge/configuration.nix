{ modulesPath, ... }:
{
	imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

	nixpkgs.hostPlatform = "x86_64-linux";

	boot.loader.grub = {
		enable = true;
		efiSupport = true;
		efiInstallAsRemovable = true;
	};
	boot.initrd.availableKernelModules = [ "ahci" "xhci_pci" "virtio_pci" "virtio_scsi" "sd_mod" "sr_mod" ];

	networking = {
		hostName = "forge";
		useNetworkd = true;
		useDHCP = false;
		firewall.enable = true;
	};

	systemd.network.networks."10-wan" = {
		matchConfig.MACAddress = "92:00:0a:c6:6d:f6";
		networkConfig.DHCP = "ipv4";
		address = [ "2a01:4f9:c015:7436::1/64" ];
		routes = [ { Gateway = "fe80::1"; } ];
	};

	services.openssh = {
		enable = true;
		settings = {
			PasswordAuthentication = false;
			KbdInteractiveAuthentication = false;
			PermitRootLogin = "prohibit-password";
		};
	};

	users.users.root.openssh.authorizedKeys.keyFiles = [ ../../keys/forkejo-admin.pub ];

	nix.settings.experimental-features = [ "nix-command" "flakes" ];

	system.stateVersion = "26.05";
}
