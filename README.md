# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Root filesystem is in RAM except for paths in `environment.persistence`.

| Host    | Provider                | Configuration              |
| ------- | ----------------------- | -------------------------- |
| `forge` | Hetzner Cloud, Helsinki | [hosts/forge](hosts/forge) |

The admin ssh key (`keys/forkejo-admin.pub`) is protected by biometrics. Forge's host key is pinned in `keys/known_hosts`.

- Installs of a host:

   1. Boot the host into a rescue system that accepts the admin key
   2. Run:

   ```sh
   # <files> is the directory with the host key (nix/persist/etc/ssh/ssh_host_ed25519_key)
   nix run --inputs-from . nixos-anywhere -- --flake .#forge --build-on remote --extra-files <files> root@<ip>
   ```

- Changes to host:

   1. Run:

   ```sh
   nixos-rebuild switch --flake .#forge --target-host root@<ip> --build-host root@<ip>
   ```

- Adding directory in `environment.persistence`:

   1. Run `nixos-rebuild boot` and reboot
   - Don't use `switch`, otherwise services write to the RAM disk before the directory is mounted

- Actions runs only for `forkejo-builds/rebuild` powered by [forgejo-actions-orchestrator](https://git.hloth.dev/hloth/forgejo-actions-orchestrator)

## Embargoed fixes

forkejo.org runs a private build of Forkejo that includes embargoed security vulnerability fixes that aren't public yet - see `pkgs/forkejo-unpublished.nix`

- Deployment of unpublished builds and offline deployment:

  ```sh
  # needs the .xz file in the host's store
  nix store add --mode flat --hash-algo sha256 forgejo-17.0.4-1-linux-amd64.xz
  nix copy --to ssh://root@<ip> /nix/store/b69zkg3bn5d95w6vahx61gjywjw03f1b-forgejo-17.0.4-1-linux-amd64.xz
  ```

## Backups

Backups are made with restic (password is at `/nix/persist/secrets/restic-password`) and stored in a separate Hetzner storage box (host key: `SHA256:XqONwb1S0zuj5A1CDxpOSuD2hnAArV1A3wKY7Z3sdgM`) with SSH key authorization (public key: `/nix/persist/secrets/storagebox_ed25519.pub`) limited to Hetzner network. Storage Box snapshots are kept for 10 days and can't be deleted by host.

Creation of backups:

```sh
systemctl start restic-backups-forge && restic-forge snapshots
# stops Forgejo and prevents new deployments until the backup ends
```

Rollbacks:

```sh
systemctl stop restic-backups-forge.timer
systemctl is-active restic-backups-forge # must print "inactive"
systemctl stop forgejo
find /var/lib/forgejo -mindepth 1 -delete
restic-forge restore <snapshot> --target / --include /var/lib/forgejo
systemctl start forgejo restic-backups-forge.timer
```

## License

Forkejo logo: see [forkejo/branding](https://forkejo.org/forkejo/branding)

Code: [MIT](./LICENSE)
