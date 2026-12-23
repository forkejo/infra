# Forkejo infrastructure

NixOS configuration of `forge`, the server of forkejo.org at Hetzner Cloud in Helsinki: [hosts/forge](hosts/forge)

- The root filesystem is in RAM. Only `/nix`, `/boot` and the paths in `environment.persistence` survive a reboot, except `/tmp`.
- The admin SSH key (`keys/forkejo-admin.pub`) is protected by biometrics. The server's host key is pinned in `keys/known_hosts`.
- Actions run only for `forkejo-builds/rebuild`, on machines rented by [forgejo-actions-orchestrator](https://git.hloth.dev/hloth/forgejo-actions-orchestrator).

## Installing

Boot the server into a rescue system that accepts the admin key, then run:

```sh
# <files> is a directory with the host key in nix/persist/etc/ssh/ssh_host_ed25519_key
nix run --inputs-from . nixos-anywhere -- --flake .#forge --build-on remote --extra-files <files> root@<ip>
```

## Deploying

```sh
nix run --inputs-from . nixpkgs#nixos-rebuild-ng -- switch --no-reexec --flake .#forge --target-host root@<ip> --build-host root@<ip>
```

After adding a directory to `environment.persistence`, use `boot` instead of `switch` and reboot. With `switch`, services write to the RAM disk before the directory is mounted.

Use `dry-activate` instead of `switch` to see what would restart. SSH has to use the admin key:

```sh
export NIX_SSHOPTS="-o IdentityFile=$PWD/keys/forkejo-admin.pub -o IdentitiesOnly=yes -o UserKnownHostsFile=$PWD/keys/known_hosts"
```

## Unpublished builds

forkejo.org runs a private build with fixes for vulnerabilities that aren't public yet: `pkgs/forkejo-unpublished.nix`.

Before deploying an unpublished build, or any build while forkejo.org is down, copy its `.xz` file to the server's store:

```sh
nix copy --to ssh://root@<ip> "$(nix store add --mode flat --hash-algo sha256 forgejo-<version>-linux-amd64.xz)"
```

## Backups

restic backs up Forgejo every night to a Hetzner Storage Box, which accepts connections only from Hetzner's network. The Storage Box keeps its own snapshots for 10 days, and the server can't delete them. The restic password and the SSH key are in `/nix/persist/secrets`.

Back up now:

```sh
# Forgejo stays stopped until the backup ends, even if you deploy in the meantime
systemctl start restic-backups-forge && restic-forge snapshots
```

Restore a snapshot:

```sh
systemctl stop restic-backups-forge.timer
systemctl is-active restic-backups-forge # "activating" or "deactivating": a backup is still running, wait for it to end
systemctl stop forgejo
find /var/lib/forgejo -mindepth 1 -delete
restic-forge restore <snapshot> --target / --include /var/lib/forgejo
systemctl start forgejo restic-backups-forge.timer
```

## License

[MIT](LICENSE), except the Forkejo logo: see [forkejo/branding](https://forkejo.org/forkejo/branding)
