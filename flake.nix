{
	description = "Forkejo infrastructure";

	inputs = {
		nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
		disko = {
			url = "github:nix-community/disko";
			inputs.nixpkgs.follows = "nixpkgs";
		};
	};

	outputs = { nixpkgs, disko, ... }: {
		nixosConfigurations.forge = nixpkgs.lib.nixosSystem {
			modules = [
				disko.nixosModules.disko
				./hosts/forge/configuration.nix
				./hosts/forge/disk.nix
			];
		};
	};
}
