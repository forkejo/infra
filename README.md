# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Every change to a server is a commit here.

| Host    | Provider                | Configuration              |
| ------- | ----------------------- | -------------------------- |
| `forge` | Hetzner Cloud, Helsinki | [hosts/forge](hosts/forge) |

## Hardening

- Root filesystem in RAM: only paths in `environment.persistence` survive a reboot.
- The private key of `keys/forkejo-admin.pub` is in Secretive and needs Touch ID for every use.
- The SSH host key is generated before installation and pinned in `keys/known_hosts`.

## Installing a host

Boot the host into a rescue system that accepts the admin key. `<files>` holds the host key at `nix/persist/etc/ssh/ssh_host_ed25519_key`.

```sh
nix run --inputs-from . nixos-anywhere -- --flake .#forge --build-on remote --extra-files <files> root@<ip>
```

## Changing a host

```sh
nixos-rebuild switch --flake .#forge --target-host root@<ip> --build-host root@<ip>
```

- New directory in `environment.persistence`: use `nixos-rebuild boot` and reboot. With `switch`, services write to the RAM disk before the directory is mounted.

## Forge

- nginx, not Caddy: its built-in `limit_req` rate-limits sign-in, sign-up and two-factor. Caddy needs the third-party `caddy-ratelimit` plugin.
- The binary is the release asset, pinned by the hashes in the release's signed `SHA256SUMS`.
- `pkgs/forkejo-unpublished.nix` pins a build with fixes under embargo. It's deleted when the fixes are released.
- Unpublished builds, or deploying while the forge is down (the asset URL is on the forge), need the `.xz` file in the host's store first:

  ```sh
  nix store add --mode flat --hash-algo sha256 forgejo-17.0.4-1-linux-amd64.xz
  nix copy --to ssh://root@<ip> /nix/store/b69zkg3bn5d95w6vahx61gjywjw03f1b-forgejo-17.0.4-1-linux-amd64.xz
  ```

- Logo: the [Forgejo logo](https://codeberg.org/forgejo/governance/src/branch/main/branding#logo) by Caesar Schinas with the F changed to a K, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). PNG files are rendered from the SVG files with `rsvg-convert`.
- Actions runs only for `forkejo-builds/rebuild`, whose account owns nothing else.

### Opening registration

On an empty forge the first web sign-up becomes site administrator, so:

1. Deploy with `DISABLE_REGISTRATION = true`.
2. Create the administrator. The random password must be changed at the first login:
   ```sh
   ssh root@<ip> runuser -u git -- forgejo --work-path /var/lib/forgejo --config /var/lib/forgejo/custom/conf/app.ini admin user create --admin --username <name> --email <name>@noreply.localhost --random-password --must-change-password
   ```
3. Create the `forkejo` organization, and private organizations that reserve names like `security` and `forgejo`. Forgejo reserves `admin`, `api` and `user` itself.
4. Lift the 1 GiB quota of the administrator and `forkejo`, with an `admin`-scope token:
   ```sh
   api=https://forkejo.org/api/v1/admin/quota/groups
   curl -fsS -H "Authorization: token $token" -H 'Content-Type: application/json' -d '{"name":"staff","rules":[{"name":"unlimited","limit":-1,"subjects":["size:all"]}]}' $api
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/<name>
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/forkejo
   ```
5. Deploy with `DISABLE_REGISTRATION = false`.

## Backups

- Forgejo is stopped during a backup, and a deploy doesn't start it again.
- The host has an SSH key for one sub-account, not the Storage Box password.
- Storage Box snapshots keep 10 days, and the host can't delete them.
- Nothing alerts on failed runs yet: check `restic-forge snapshots` weekly.

### Setting up

1. In Hetzner Console, in a project for backups with delete protection: order a BX11 in Falkenstein (FSN1). SSH on, Samba, WebDAV and external reachability off. Daily snapshots, keep 10.
2. Create a sub-account with SSH, its own home directory and a long random password. Set `account`, `host` and `enable = true` in `forkejo.backup`, then deploy. The host generates `/nix/persist/secrets/storagebox_ed25519`.
3. Generate the restic password and keep it with the release key:
   ```sh
   openssl rand -base64 48 > <vault>/forkejo-restic-password
   ssh root@<ip> 'umask 077; mkdir -p /nix/persist/secrets; cat > /nix/persist/secrets/restic-password' < <vault>/forkejo-restic-password
   ```
4. Install the host's key in the sub-account. This runs on the host because the Storage Box only accepts Hetzner's network. The host pins Hetzner's host key `SHA256:XqONwb1S0zuj5A1CDxpOSuD2hnAArV1A3wKY7Z3sdgM`. It asks for the sub-account's password:
   ```sh
   ssh -t root@<ip> 'mkdir -p ~/.ssh && ssh-copy-id -p 23 -s -f -i /nix/persist/secrets/storagebox_ed25519.pub <sub-account>@<sub-account host>'
   ```
5. Run the first backup:
   ```sh
   ssh root@<ip> 'systemctl start restic-backups-forge && restic-forge snapshots'
   ```

### Restoring

Pick a snapshot from `restic-forge snapshots`. `systemctl is-active` must print `inactive`, otherwise wait for the backup to finish:

```sh
systemctl stop restic-backups-forge.timer
systemctl is-active restic-backups-forge
systemctl stop forgejo
find /var/lib/forgejo -mindepth 1 -delete
restic-forge restore <snapshot> --target / --include /var/lib/forgejo
systemctl start forgejo restic-backups-forge.timer
```

On a new host:

1. Do setup steps 2 and 3 with the existing sub-account and the password from the vault.
2. Replace the sub-account's keys, so the old host's key stops working (`put` overwrites):
   ```sh
   ssh -t root@<ip> sftp -P 23 <sub-account>@<sub-account host>
   sftp> put /nix/persist/secrets/storagebox_ed25519.pub .ssh/authorized_keys
   ```
3. Restore as above. The `git` user has the fixed ID 41, so restored files keep their owner.

If the old host may have been compromised, start a new restic repository in a new directory with a new password.
