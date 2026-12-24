{
	description = "Forkejo infrastructure";

	inputs = {
		nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
		disko = {
			url = "github:nix-community/disko";
			inputs.nixpkgs.follows = "nixpkgs";
		};
		impermanence.url = "github:nix-community/impermanence";
		nixos-anywhere = {
			url = "github:nix-community/nixos-anywhere";
			inputs.nixpkgs.follows = "nixpkgs";
			inputs.disko.follows = "disko";
		};
	};

	outputs = { nixpkgs, disko, impermanence, ... }: {
		nixosConfigurations.forge = nixpkgs.lib.nixosSystem {
			modules = [
				disko.nixosModules.disko
				impermanence.nixosModules.impermanence
				./hosts/forge/configuration.nix
				./hosts/forge/disk.nix
			];
		};
	};
}
