# AGENTS.md

Personal NixOS (x86_64-linux) config, channel-based — the stable release is `nixosRelease` in `sources.nix`. There is **no** `flake.nix`; `<nixpkgs>` / `<unstable>` resolve from `NIX_PATH`/channels. Usage is in `README.md`, script parameters in `scripts/README.md`; `.github/skills/` holds repo-specific audit and remote-sync workflows. No CI or pre-commit config; `make check` is the full verification.

## Commands

- `NIX_BUILD_HOST` (`x1-carbon-8th` | `surface-laptop-3` | `ryzen-4750g` | `vm-image` | `usb-boot-stick`, discovered from `hosts/*/default.nix`) is mandatory — `main.nix` throws without it. `sudo` strips env vars, so use `sudo env NIX_BUILD_HOST=<host> nixos-rebuild switch` (same for `build`, `nixos-install`, and `make check-local`).
- `make` alone runs `make check` (= `check-syntax` → `check-modules` → `check-hosts` → `check-scripts`). `make check-syntax` combines `check-nix-syntax` (Nix parsing, no channels) and `check-shell-syntax` (Bash parsing, no Nix).
- Full `make check` takes minutes (14+ separate Nix evaluations). Iterate with auto-discovered focused targets instead: `make check-module-<name>`, `make check-host-<name>`, `make check-script-<name>`, where `<name>` is the filename stem under `tests/{modules,hosts,scripts}/`.
- `make check-local` evaluates the machine-local config; set `NIX_BUILD_HOST`, plus `LOCAL_CONFIG=/etc/nixos/configuration.nix` when not using the repo's `configuration.nix`.
- `make fmt` runs `nixfmt` via `nix-shell -p nixfmt` over `NIX_SOURCES` only (`main.nix`, `sources.nix`, `hosts`, `packages`, `profiles`, `services`, `system`, `tests`) — never the root `configuration.nix` / `hardware-configuration.nix` or `hosts/vm-image/local.nix`.
- Tests need `<nixpkgs>` resolvable via `NIX_PATH`/channels; full and GUI checks also need `<unstable>`. `NIX_EVAL` in the `Makefile` unsets `NIXPKGS_ALLOW_UNFREE` and `tests/lib.nix` forces `allowUnfree = false`, so exporting it changes nothing.

## Architecture

- `main.nix` is the sole entrypoint: throws unless `NIX_BUILD_HOST` names a `hosts/*/` dir, then imports `hosts/<host>/default.nix` and sets `networking.hostName` (via `mkDefault`) plus `environment.variables.NIX_BUILD_HOST`. `system/autoupgrade.nix` forwards that var into `nixos-upgrade`, but is wired only into `tests/modules/system.nix`, not any host.
- Profiles layer `base.nix` → `desktop.nix` → `workstation.nix` → `laptop.nix` for GUI systems and `base.nix` → `network.nix` for headless network workstations/routers/VMs, with `develop.nix` providing the reusable development toolchain (`nix-ld`, `direnv`, compilers, Nix/CLI dev tools). `surface-laptop-3` imports `laptop` (plus `system/ld.nix` and lightweight user runtime tools in `tuning.nix`); `x1-carbon-8th` imports `laptop` + `develop`; `ryzen-4750g` imports `workstation` + `develop`; `vm-image` imports `network`; `usb-boot-stick` imports `base`. Keep accounts, `trusted-users`, kernel and hardware policy in `hosts/<host>/`, and keep shared services and software package selections in `profiles/`, `services/`, and `packages/`.
- Relative import depth is a hard convention: `hosts/<host>/*.nix` use `../../{profiles,system,services,packages}/…`, while `profiles/`, `services/`, `system/`, `packages/` use `../…`. `imports = [ … ]` belongs at the top of each module.
- `workstation.users` / `workstation.userPackages` are custom options from `packages/user-packages.nix`: shared apps are assigned to named users, not `environment.systemPackages`. `packages/gui.nix` and `packages/vscode.nix` gate GUI/VS Code packages on `workstation.users` and `hasGui`.
- `sources.nix` is the single source for channel URLs, substituters, Flathub and dev mirrors — imported by Nix modules and evaluated by `scripts/channel.sh` / `nixconfig.sh`. Changing a channel URL also requires re-running `nix-channel --add` on the machine.
- `system/mainland.nix` (via `profiles/base.nix`) is the only module that sets language-mirror variables and files; toolchain modules (`packages/golang.nix`, `packages/rustup.nix`) must not duplicate them. Cargo ignores `[source]` tables in `CARGO_*` env vars, so it links `~/.cargo/config.toml` → `/etc/cargo/mainland.toml` for each `workstation.users` account through user tmpfiles `L` (never overwrites). `nix.envVars.GOPROXY` lands in `environment.sessionVariables` at normal priority, so overriding the session value needs `lib.mkForce`.
- `system/networking.nix` is imported through `profiles/base.nix`: IPv6 is disabled by the overridable `networking.enableIPv6 = lib.mkDefault false` default and the conditional `ipv6.disable=1` kernel parameter. Re-enabling `networking.enableIPv6` omits that parameter; apply IPv6 changes with a reboot. AdGuard Home also suppresses AAAA responses.
- `services/sshd.nix` defaults to public-key-only SSH with firewall access. `system/security.nix` force-limits TCP openings to `services.openssh.ports` only when SSH and `openFirewall` are enabled; otherwise no TCP ports are opened. UDP/ranges remain blocked; ping defaults on and is overridable.
- `system/power.nix` routes logind lid events and Plasma sleep defaults through suspend-then-hibernate; plain `systemctl suspend` does not start its hibernation timer. Plasma user-level `powerdevilrc` can override system defaults. `system/zram.nix` centralizes `zramSwap` (`zstd`, 25% default, priority 100) and VM writeback sysctls for workstation/laptop host tunings (`hosts/*/tuning.nix`). `services/samba-client.nix` supplies client tools/KIO plugins without enabling the server; `packages/qemu-headless.nix` owns the VM's no-GUI policy.
- `<unstable>` may only be imported lazily by `packages/vscode.nix`. Headless checks pass `-I unstable=tests/fixtures/no-unstable.nix` (a `throw`) via the `Makefile`'s hardcoded `HEADLESS_CHECKS` list, so headless hosts must not require it.

## Tests

- Pure NixOS module evaluation via `tests/lib.nix` (`eval-config.nix`) — never builds or switches. It injects fake `/`, `/boot`, `/efi` mounts, one fake swap device, a fixed `system.stateVersion` independent of the channel release, and disables GRUB, so the real hardware config is unused.
- Module/host tests import `../lib.nix` and must evaluate to a JSON attrset from `t.check "<suite>" { name = bool; }`; `t.check` throws on any false. Helpers: `t.eval`, `t.validSystem`, `t.hasPackages`, `t.workstationHost` (shared workstation/laptop host assertions).
- `tests/hosts/*.nix` filenames must equal host directory names, since `make check-host-<name>` sets `NIX_BUILD_HOST=$*` from the target name.
- `tests/scripts/*.sh` are standalone Bash scripts run directly without Nix; they stub `nix`, `nix-channel`, `lsblk`, etc. and never touch real channels or disks.
- **Adding a host** needs `hosts/<name>/default.nix` and `tests/hosts/<name>.nix`; discovery and selection coverage are automatic. If it must not need `<unstable>`, also add its target to `HEADLESS_CHECKS` in the `Makefile`. New module/script tests need no Makefile change.
- `system/swap.nix` (imported by `profiles/laptop.nix`) throws unless laptop hosts (`x1-carbon-8th`, `surface-laptop-3`) have exactly one `/dev/` swap device without random encryption; zram does not satisfy it.

## Gotchas

- Root `configuration.nix`, `hardware-configuration.nix`, and optional `hosts/vm-image/local.nix` are gitignored and machine-local. Never commit them or copy their disk UUIDs between hosts; `nixos-generate-config` owns `hardware-configuration.nix`.
- Shared modules must never fall back to a personal account: `services/syncthing.nix` configures nothing unless `workstation.users` is set.
- Do not add per-connection NetworkManager IPv6 workarounds: shared `system/networking.nix` owns the system-wide default and conditional kernel disable parameter.
- `.nix` uses 2-space indent / `nixfmt`. `scripts/*.sh` indent with tabs, but `tests/scripts/*.sh` use 2 spaces; all use `set -euo pipefail`. Commits use Conventional Commits with scope (`feat(nixos):`, `fix(scripts):`, `test:`, `docs:`).
