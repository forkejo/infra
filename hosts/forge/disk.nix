{
	disko.devices = {
		disk.main = {
			type = "disk";
			device = "/dev/sda";
			content = {
				type = "gpt";
				partitions = {
					bios = {
						size = "1M";
						type = "EF02";
					};
					esp = {
						size = "512M";
						type = "EF00";
						content = {
							type = "filesystem";
							format = "vfat";
							mountpoint = "/boot";
							mountOptions = [ "umask=0077" ];
						};
					};
					nix = {
						size = "100%";
						content = {
							type = "filesystem";
							format = "ext4";
							mountpoint = "/nix";
						};
					};
				};
			};
		};
		nodev."/" = {
			fsType = "tmpfs";
			mountOptions = [ "size=512M" "mode=755" ];
		};
	};
}
