# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Every change to a server is a commit in this repository.

| Host | Provider | Configuration |
|-|-|-|
| `forge` | Hetzner Cloud, Helsinki | [hosts/forge](hosts/forge) |

## Installing a host

The host is booted into Hetzner's rescue system with the admin key, then installed with [nixos-anywhere](https://github.com/nix-community/nixos-anywhere). The disk layout comes from `disk.nix` ([disko](https://github.com/nix-community/disko)). The system is built on the host, since this configuration targets x86_64 Linux.

```sh
nix run github:nix-community/nixos-anywhere -- --flake .#forge --build-on remote root@<ip>
```

## Changing a host

```sh
nixos-rebuild switch --flake .#forge --target-host root@<ip> --build-host root@<ip>
```

`keys/forkejo-admin.pub` is the only key that can log in. Its private key is in the admin's Secure Enclave (Secretive) and requires Touch ID for every use.
