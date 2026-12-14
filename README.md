# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Every change to a server is a commit in this repository.

| Host | Provider | Configuration |
|-|-|-|
| `forge` | Hetzner Cloud, Helsinki | [hosts/forge](hosts/forge) |

## Hardening

- The root filesystem is a RAM disk. Only the paths listed under `environment.persistence` in the host's configuration survive a reboot, so any change made by hand disappears at the next boot.
- Users are only those declared in the configuration.
- SSH accepts only `keys/forkejo-admin.pub`. Its private key is in the admin's Secretive app and requires Touch ID for every use.
- The SSH host key is generated on the admin's machine before installation, so `keys/known_hosts` is known before the first connection.
- `modules/signed-updates.nix` lets a host pull this repository and apply only commits signed by a key in `keys/infra-signers.asc`, never an older commit. It's disabled until the repository has a public URL.

## Installing a host

The host is booted into Hetzner's rescue system with the admin key, then installed with [nixos-anywhere](https://github.com/nix-community/nixos-anywhere). The disk layout comes from `disk.nix` ([disko](https://github.com/nix-community/disko)). The system is built on the host, since this configuration targets x86_64 Linux. `<files>` contains the pre-generated host key at `nix/persist/etc/ssh/ssh_host_ed25519_key`.

```sh
nix run --inputs-from . nixos-anywhere -- --flake .#forge --build-on remote --extra-files <files> root@<ip>
```

## Changing a host

```sh
nixos-rebuild switch --flake .#forge --target-host root@<ip> --build-host root@<ip>
```
