# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Every change to a server is a commit here.

| Host    | Provider                | Configuration              |
| ------- | ----------------------- | -------------------------- |
| `forge` | Hetzner Cloud, Helsinki | [hosts/forge](hosts/forge) |

## Hardening

- Root filesystem in RAM: only paths in `environment.persistence` survive a reboot.
- Only users declared in the configuration exist.
- SSH accepts only `keys/forkejo-admin.pub`. Its private key is in Secretive and needs Touch ID for every use.
- The SSH host key is generated before installation and pinned in `keys/known_hosts`.
- `modules/signed-updates.nix` applies only newer commits of this repository signed by `keys/infra-signers.asc`. Disabled.

## Installing a host

- Boot Hetzner's rescue system with the admin key.
- [disko](https://github.com/nix-community/disko) partitions the disk from `disk.nix`.
- The system is built on the host (x86_64 Linux).
- `<files>` holds the host key at `nix/persist/etc/ssh/ssh_host_ed25519_key`.

```sh
nix run --inputs-from . nixos-anywhere -- --flake .#forge --build-on remote --extra-files <files> root@<ip>
```

## Changing a host

```sh
nixos-rebuild switch --flake .#forge --target-host root@<ip> --build-host root@<ip>
```

- New directory in `environment.persistence`: use `nixos-rebuild boot` and reboot. With `switch`, services write to the RAM disk before the directory is mounted.

## Forge

- Forgejo at https://forkejo.org, configured in `hosts/forge/forgejo.nix`.
- nginx with Let's Encrypt. `limit_req` allows 10 sign-in, sign-up and two-factor requests per minute per IP. Caddy would need the third-party `caddy-ratelimit` plugin for that.
- Git over SSH: system OpenSSH, user `git`.
- No outgoing email.
- Binary: the Forkejo release asset, not a nixpkgs build.
  - `pkgs/forkejo.nix` pins the SHA-256 of the `.xz` file and checks the SHA-256 of the binary, both from the signed `SHA256SUMS`.
  - `environment-to-ini` comes from nixpkgs' build of the same Forgejo version.
- Fixes under embargo run before they're published: `pkgs/forkejo-unpublished.nix` pins that build by the same two hashes. Deleted when the fixes are released.
- Unpublished builds, or deploying while the forge is down (the asset URL is on the forge), need the `.xz` file in the host's store first:

  ```sh
  nix store add --mode flat --hash-algo sha256 forgejo-17.0.4-1-linux-amd64.xz
  nix copy --to ssh://root@<ip> /nix/store/b69zkg3bn5d95w6vahx61gjywjw03f1b-forgejo-17.0.4-1-linux-amd64.xz
  ```

- `hosts/forge/custom` is linked into Forgejo's custom directory: sign-up form, footer, images. Forgejo isn't patched.
- Logo: the [Forgejo logo](https://codeberg.org/forgejo/governance/src/branch/main/branding#logo) by Caesar Schinas with the F changed to a K, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). `favicon.svg` is a tighter crop. PNG files are rendered with `rsvg-convert`.
- Actions: only for `forkejo-builds/rebuild`, whose account owns nothing else. Off for new repositories. The forge runs no jobs.
- Accounts:
  - Sign-up asks for a username and a password. The form fills in `<username>@noreply.localhost`, the only accepted domain.
  - Captcha on sign-up and login.
  - New accounts can't create organizations.
  - Git over HTTPS and the API take access tokens, not passwords.
  - Quota: 1 GiB per account and organization. Pushes: at most 500 MiB.

### Opening registration

Open since 2026-12-15. On an empty forge the first web sign-up becomes site administrator, so:

1. Deploy with `DISABLE_REGISTRATION = true`.
2. Create the administrator. The random password must be changed at the first login:
   ```sh
   ssh root@<ip> runuser -u git -- forgejo --work-path /var/lib/forgejo --config /var/lib/forgejo/custom/conf/app.ini admin user create --admin --username <name> --email <name>@noreply.localhost --random-password --must-change-password
   ```
3. Create the `forkejo` organization, and private organizations that reserve names like `security` and `forgejo`. Forgejo reserves `admin`, `api` and `user` itself.
4. Lift the quota of the administrator and `forkejo`, with an `admin`-scope token:
   ```sh
   api=https://forkejo.org/api/v1/admin/quota/groups
   curl -fsS -H "Authorization: token $token" -H 'Content-Type: application/json' -d '{"name":"staff","rules":[{"name":"unlimited","limit":-1,"subjects":["size:all"]}]}' $api
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/<name>
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/forkejo
   ```
5. Deploy with `DISABLE_REGISTRATION = false`.

## Backups

- `modules/storagebox-backup.nix`: nightly [restic](https://restic.net) backup of `/var/lib/forgejo` to a Hetzner Storage Box over SFTP.
- Forgejo is stopped while restic reads. A deploy during the backup doesn't start it.
- Weekly: retention policy, and a check that reads back a random 5%.
- Encrypted with `/nix/persist/secrets/restic-password`.
- The host has an SSH key for one sub-account, not the Storage Box password.
- Storage Box snapshots keep 10 days, and the host can't delete them.
- Failed runs show in `systemctl list-units --failed`. Nothing alerts yet: check `restic-forge snapshots` weekly.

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
