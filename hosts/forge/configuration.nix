{ modulesPath, ... }:
{
	imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

	nixpkgs.hostPlatform = "x86_64-linux";

	boot.loader.grub = {
		enable = true;
		efiSupport = true;
		efiInstallAsRemovable = true;
	};

	networking = {
		hostName = "forge";
		useDHCP = true;
		firewall.enable = true;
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
