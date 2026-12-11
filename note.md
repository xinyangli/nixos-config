# nix-tree

Demonstrate disk usage by nix-store path.

## Devbox bootstrap

Rebuild an ephemeral Linux devbox (installs Nix if missing, supports rootless fallback, enables flakes, and runs Home Manager with `-b` backups):

```sh
curl -fsSL https://raw.githubusercontent.com/xinyangli/nixos-config/deploy-next/scripts/bootstrap-devbox.sh | bash
```

If Nix is already installed and you want to activate directly:

```sh
nix run --extra-experimental-features "nix-command flakes" github:nix-community/home-manager -- \
  switch --flake github:xinyangli/nixos-config#xin-devbox --impure -b hm-bak
```

Optional machine-local / corp overrides stay out of git in `~/.config/devbox/env` (read by `bootstrap-devbox.sh`, e.g. `DEVBOX_NIX_EXTRA_SUBSTITUTERS`, `DEVBOX_GIT_EMAIL`, `DEVBOX_FLAKE`), `~/.config/git/config.local`, and `~/.config/devbox/{bashrc.local,config.local.fish}`.

## Tools

- new sops key should be added by using `sops updatekeys`

### OATH TOTP seed rotation

Generate and encrypt a new shared seed, print its Base32 value, and display an authenticator QR code:

```sh
nix shell nixpkgs#sops nixpkgs#oath-toolkit nixpkgs#qrencode
./scripts/rotate-oath-secret.sh
```

The script updates `machines/secrets.yaml` but does not deploy it or reset per-host replay state.

After changing `oath.users.oath` in `machines/secrets.yaml` and deploying, each host intentionally keeps its existing writable credential and replay state. As root on each host, reset it only for rotation or recovery:

```sh
mv /var/lib/oath/users.oath /var/lib/oath/users.oath.previous
systemctl restart oath-usersfile.service
```

Verify TOTP authentication before deleting `/var/lib/oath/users.oath.previous`. Never reset the file during normal activation.

### Overriding cargoHash of buildRustPackage

See [this post](https://discourse.nixos.org/t/is-it-possible-to-override-cargosha256-in-buildrustpackage/4393/25)

```
package = pkgs.spotifyd.overrideAttrs (
  finalAttrs: prevAttrs: {
    version = "0.4.2";
    src = pkgs.fetchFromGitHub {
      owner = "Spotifyd";
      repo = "spotifyd";
      tag = "v0.4.2";
      hash = "sha256-+t6z2cenw0fU5onl5F5vtk7Hr24IzTCAee+Lcnd7aT4=";
    };
    cargoDeps = prevAttrs.cargoDeps.overrideAttrs (prevAttrs: {
      vendorStaging = prevAttrs.vendorStaging.overrideAttrs {
        inherit (finalAttrs) src version;
        outputHash = "sha256-rv4FWyciv6vDKtD7moJppY3tOJb0B3ezE9HgCLNhIo8=";
      };
    });
  }
);
```

## Atuin sync

- Mesh-only endpoint: `https://atuin.u.xiny.li` on biotite. The `xin` account is provisioned and registration is disabled.
- Clients use `sync_address = "https://atuin.u.xiny.li"` in `home/xin/cli/essential.nix`.
- The `atuin` PostgreSQL database is created from `template0` because the existing `template1` has a collation version mismatch. Existing `postgresqlBackup` covers it.
- Caddy serves the endpoint on port 443 with separate mesh/public systemd sockets. Socket activation requires `auto_https disable_redirects`; automatic redirect listeners otherwise reuse the TLS FD and intermittently return plaintext during handshakes. Public redirects use an explicit HTTP listener on port 80.

## Tests

Interactive tests: 

```
nix-build . -A nixosTests.login.driverInteractive
```

## Waiting for update

### spotifyd

nixpkgs pr: https://github.com/NixOS/nixpkgs/pull/463287

### Niri

- Waiting for [shm screenshare support](https://patch-diff.githubusercontent.com/raw/YaLTeR/niri/pull/1791.diff) to be merged.


## TODO
- [x] change caddy admin to unix socket 
- [ ] admin config persist = false
- [x] synapse jmalloc
- [ ] backup all directories under /var/lib/forgejo
- [ ] collect caddy access logs with promtail (waiting for caddy v2.9.0 release after which log file mode can be set)
- [ ] update "https" to "https-file" with dae 1.0.0
- [ ] move away from dnspod
- [ ] kanimd does not reload certificate after acme renewal (see [kanidm/kanidm#3378](https://github.com/kanidm/kanidm/issues/3378))
