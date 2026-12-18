# Forkejo infrastructure

NixOS configuration of the Forkejo servers. Every change to a server is a commit in this repository.

| Host    | Provider                | Configuration              |
| ------- | ----------------------- | -------------------------- |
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

A change that adds a directory to `environment.persistence` must be deployed with `nixos-rebuild boot` and a reboot instead. On `switch`, services create files in the directory on the RAM disk before the persistent directory is mounted over it.

## Forge

`hosts/forge/forgejo.nix` runs Forgejo at https://forkejo.org, behind nginx with a Let's Encrypt certificate. Git over SSH goes through the system OpenSSH as the user `git`. The forge sends no email.

nginx rate-limits sign-in, sign-up and two-factor requests to 10 per minute per IP with its built-in `limit_req`. Caddy would need the third-party `caddy-ratelimit` plugin and a custom build for that, so the forge stays on nginx.

The Forgejo binary is the Forkejo release asset itself, not a build from nixpkgs. `pkgs/forkejo.nix` pins the SHA-256 of the `.xz` asset and checks the SHA-256 of the unpacked binary; both values come from the release's signed `SHA256SUMS`. The NixOS module also needs `environment-to-ini` to write `app.ini`, which is taken from the nixpkgs build of the same Forgejo version.

The asset's URL points to the forge itself, so it doesn't resolve while the forge is down or not installed yet. In that case, add the asset to the host's store before deploying:

```sh
nix store add --mode flat --hash-algo sha256 forgejo-17.0.4-1-linux-amd64.xz
nix copy --to ssh://root@<ip> /nix/store/b69zkg3bn5d95w6vahx61gjywjw03f1b-forgejo-17.0.4-1-linux-amd64.xz
```

Security fixes that are still under embargo run on the forge before they are published. Until then, `pkgs/forkejo-unpublished.nix` pins a build of the release with those fixes, by the same two hashes, and `pkgs/forkejo.nix` takes the `.xz` file from the host's store instead of downloading it. Add the `.xz` file to the host's store the same way as above before deploying. The file is deleted when the fixes are released.

Files in `hosts/forge/custom` are linked into Forgejo's custom directory. They change the sign-up form, the footer and the images through Forgejo's own hooks, without patching Forgejo.

The logo is the [Forgejo logo](https://codeberg.org/forgejo/governance/src/branch/main/branding#logo) by Caesar Schinas with the letter F changed to a K, licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). `favicon.svg` is the same drawing with a tighter crop. `favicon.png` is rendered from it, and the other PNG files from `logo.svg`, with `rsvg-convert`.

Actions is enabled for one purpose: the repository `forkejo-builds/rebuild` rebuilds releases on rented machines. Its account owns nothing else, so the token that registers the runners can't write to the fork. New repositories have Actions off, and the forge itself runs no jobs.

### Opening registration

Registration has been open since 2026-12-15. On a new, empty forge, the first account that signs up through the web form becomes a site administrator, so registration has to stay closed until the administrator exists:

1. Deploy with `DISABLE_REGISTRATION = true`.
2. Create the administrator. The command prints a random password, which must be changed at the first login:
   ```sh
   ssh root@<ip> runuser -u git -- forgejo --work-path /var/lib/forgejo --config /var/lib/forgejo/custom/conf/app.ini admin user create --admin --username <name> --email <name>@noreply.localhost --random-password --must-change-password
   ```
3. Create the `forkejo` organization, and private organizations for names that strangers shouldn't take, like `security` or `forgejo`. Forgejo already reserves names like `admin`, `api` and `user`.
4. Every account and organization has a 1 GiB quota. Lift it for the administrator and the `forkejo` organization with an access token that has the `admin` scope:
   ```sh
   api=https://forkejo.org/api/v1/admin/quota/groups
   curl -fsS -H "Authorization: token $token" -H 'Content-Type: application/json' -d '{"name":"staff","rules":[{"name":"unlimited","limit":-1,"subjects":["size:all"]}]}' $api
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/<name>
   curl -fsS -X PUT -H "Authorization: token $token" $api/staff/users/forkejo
   ```
5. Set `DISABLE_REGISTRATION = false` and deploy.

Forgejo can't register an account without an email address. `hosts/forge/custom/templates/custom/signup_top.tmpl` hides that field and fills in `<username>@noreply.localhost`, so people only enter a username and a password. New accounts can't create organizations, and Forgejo accepts only `@noreply.localhost` addresses, so users can't claim others' addresses (see `fix/noreply-address-claim` in the fork's `PATCHES.md`). Sign-up and login ask for a captcha. Git over HTTPS and the API take access tokens, not passwords. A single push may be at most 500 MiB.

## Backups

`modules/storagebox-backup.nix` backs up `/var/lib/forgejo` every night with [restic](https://restic.net) to a Hetzner Storage Box over SFTP. Forgejo is stopped while restic reads the files, so the database and the repositories are consistent; a deploy during the backup doesn't start it again. A weekly job applies the retention policy and reads back a random 5% of the data. Restic encrypts everything with the password in `/nix/persist/secrets/restic-password`. The host has no copy of the Storage Box's password, only an SSH key for one sub-account.

The Storage Box's own snapshots keep the last 10 days of history, which the host can't delete: a compromised host could delete the restic repository, but not the snapshots.

Setting it up:

1. In Hetzner Console, create a project for the backups, with delete protection. Order a BX11 there in Falkenstein (FSN1), away from the host in Helsinki. Turn SSH support on, and Samba, WebDAV and external reachability off. Add an automatic daily snapshot plan that keeps 10 snapshots.
2. Create a sub-account with SSH support, its own home directory and a long random password. Fill `account` and `host` in `forkejo.backup` with its name and host name, set `enable = true` and deploy. The host generates `/nix/persist/secrets/storagebox_ed25519`.
3. Generate the restic password on the admin's machine, keep it with the release key, and copy it to the host. Without it, the backups can't be read:
   ```sh
   openssl rand -base64 48 > <vault>/forkejo-restic-password
   ssh root@<ip> 'umask 077; mkdir -p /nix/persist/secrets; cat > /nix/persist/secrets/restic-password' < <vault>/forkejo-restic-password
   ```
4. Install the host's public key in the sub-account. The Storage Box only accepts connections from Hetzner's network, so this runs on the host, which already pins Hetzner's published host key (`SHA256:XqONwb1S0zuj5A1CDxpOSuD2hnAArV1A3wKY7Z3sdgM`). It asks for the sub-account's password:
   ```sh
   ssh -t root@<ip> 'mkdir -p ~/.ssh && ssh-copy-id -p 23 -s -f -i /nix/persist/secrets/storagebox_ed25519.pub <sub-account>@<sub-account host>'
   ```
5. Run the first backup and list it:
   ```sh
   ssh root@<ip> 'systemctl start restic-backups-forge && restic-forge snapshots'
   ```

Failed runs show in `systemctl list-units --failed`. Nothing reports them yet, so check `restic-forge snapshots` at least weekly, well within the snapshots' 10 days.

### Restoring

On the host, with the backups set up as above, pick the snapshot to restore from `restic-forge snapshots`, then:

```sh
systemctl stop restic-backups-forge.timer
systemctl is-active restic-backups-forge
systemctl stop forgejo
find /var/lib/forgejo -mindepth 1 -delete
restic-forge restore <snapshot> --target / --include /var/lib/forgejo
systemctl start forgejo restic-backups-forge.timer
```

`systemctl is-active` must print `inactive`; otherwise wait for the running backup to finish.

On a new host, do steps 2 and 3 of the setup with the existing sub-account and the restic password from the vault. Instead of step 4, replace the sub-account's keys, so the old host's key stops working; `put` in `sftp` overwrites the file:

```sh
ssh -t root@<ip> sftp -P 23 <sub-account>@<sub-account host>
sftp> put /nix/persist/secrets/storagebox_ed25519.pub .ssh/authorized_keys
```

Then restore as above. The `git` user has the fixed ID 41, so restored files keep their owner. If the old host may have been compromised, start a new repository, in a new directory with a new password, instead of writing to the old one.
