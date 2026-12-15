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

A change that adds a directory to `environment.persistence` must be deployed with `nixos-rebuild boot` and a reboot instead. On `switch`, services create files in the directory on the RAM disk before the persistent directory is mounted over it.

## Forge

`hosts/forge/forgejo.nix` runs Forgejo at https://forkejo.org, behind nginx with a Let's Encrypt certificate. Git over SSH goes through the system OpenSSH as the user `git`. The forge sends no email.

The Forgejo binary is the Forkejo release asset itself, not a build from nixpkgs. `pkgs/forkejo.nix` pins the SHA-256 of the `.xz` asset and checks the SHA-256 of the unpacked binary; both values come from the release's signed `SHA256SUMS`. The NixOS module also needs `environment-to-ini` to write `app.ini`, which is taken from the nixpkgs build of the same Forgejo version.

Until the forge serves its own releases, the asset's URL doesn't resolve. Add the asset to the host's store before the first deploy:

```sh
nix store add --mode flat --hash-algo sha256 forgejo-17.0.3-1-linux-amd64.xz
nix copy --to ssh://root@<ip> /nix/store/a5mbfr11wdvg55afannk3wfan6dil063-forgejo-17.0.3-1-linux-amd64.xz
```

### Opening registration

The first account that signs up through the web form becomes a site administrator, so registration stays closed until the administrator exists:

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

New accounts can't create organizations, and Forgejo accepts only `@noreply.localhost` addresses, so users can't claim others' addresses (see `fix/noreply-address-claim` in the fork's `PATCHES.md`). Sign-up and login ask for a captcha. Git over HTTPS and the API take access tokens, not passwords. A single push may be at most 500 MiB.
