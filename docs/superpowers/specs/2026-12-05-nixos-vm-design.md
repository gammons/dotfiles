# NixOS VM Port of ~/dotfiles — Design

Date: 2026-12-05
Status: Approved in conversation; awaiting written-spec review

## Goal

Run NixOS in a VM on the current Arch (CachyOS) laptop, reproducing the desktop
and tooling described by `~/dotfiles` (README.md and `automated_install.py`).
The config is structured so that a real-hardware host (Framework / ThinkPad) can
be added later without restructuring.

### Success criteria

- `nix flake check` passes and the VM builds from this repo.
- The VM boots to tuigreet; logging in as `grant` or `grant-work` starts swayfx
  with noctalia, using the configs from `~/dotfiles`.
- Both users get the same environment: zsh login shell, dotfiles linked per
  file into their own `~/dotfiles`, all CLI/dev tools, docker access.
- Editing an existing file in the host's `~/dotfiles` is visible inside the VM
  immediately, without rebuilding.
- The dotfiles repo is not modified, and Arch keeps working from it unchanged.

### Out of scope (this milestone)

Hardware-only items wait for a real-hardware host: LUKS/LVM disk layout,
CachyOS kernel, fprintd and its PAM/polkit setup, thinkfan, amdgpu performance
udev rule, Bluetooth xHCI workaround, monitor layout. The dotfiles' Arch-specific
paths are not fixed here (see "Known gaps").

## Decisions

| Topic | Decision |
|---|---|
| VM tooling | `nixos-rebuild build-vm` equivalent: `nix build .#nixosConfigurations.vm.config.system.build.vm` (QEMU/KVM) |
| Structure | Flake; Home Manager as a NixOS module; `hosts/` + `modules/` + `home/` |
| nixpkgs | `nixos-unstable` |
| Users | `grant` and `grant-work`, identical setup |
| Dotfiles | Home Manager per-file out-of-store symlinks into each user's live `~/dotfiles` |
| Session | greetd → `tuigreet --time --remember --cmd sway`; `programs.sway.package = pkgs.swayfx`; no uwsm |

## Layout

```
~/local_code/nixos/
├── flake.nix            inputs: nixpkgs (nixos-unstable), home-manager, dotfiles
├── flake.lock
├── hosts/vm/default.nix VM-only settings
├── modules/
│   ├── base.nix         nix settings, locale/time, users, zsh, sudo
│   ├── desktop.nix      greetd, swayfx, portals, pipewire, keyring, upower, fonts
│   ├── services.nix     NetworkManager+iwd, resolved, docker, tailscale, cups/avahi, sshd
│   └── packages.nix     system packages (CLI, dev, desktop, unfree apps)
├── home/default.nix     Home Manager module applied to both users
├── README.md            build / run / reset / update workflow
└── .gitignore           result, *.qcow2
```

`flake.nix` exposes `nixosConfigurations.vm`, composed of `hosts/vm` + all of
`modules/` + Home Manager with `home/default.nix` for each user in
`[ "grant" "grant-work" ]`. A future host adds `hosts/<name>/` and a new
`nixosConfigurations.<name>` entry reusing the same modules.

## Components

### modules/base.nix
- `nix.settings.experimental-features = [ "nix-command" "flakes" ]`;
  `nixpkgs.config.allowUnfree = true`.
- `time.timeZone = "America/New_York"`, `i18n.defaultLocale = "en_US.UTF-8"`,
  console keymap `us`.
- Users `grant` and `grant-work`: normal users, groups `wheel`, `docker`,
  `networkmanager`; shell zsh. `programs.zsh.enable = true`.
- `system.stateVersion` set to the nixpkgs release at build time.

### modules/desktop.nix
- `programs.sway` enabled with `package = pkgs.swayfx`; `extraPackages`
  replaced with the sway-related tools from the package list.
- `services.greetd` default session:
  `${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd sway`, user `greeter`.
- `xdg.portal`: wlr + gtk; ScreenCast/Screenshot routed to wlr for sway
  (mirrors the dotfiles' `xdg-desktop-portal-wlr` setup).
- `services.pipewire` with alsa (+32-bit), pulse, jack; wireplumber.
- `services.gnome.gnome-keyring.enable` (sway config launches it).
- `services.upower.enable`, `security.polkit.enable`.
- Fonts: noto-fonts, noto-fonts-cjk-sans, noto-fonts-color-emoji,
  nerd-fonts.caskaydia-mono, nerd-fonts.roboto-mono.

### modules/services.nix
- NetworkManager with `wifi.backend = "iwd"`; `services.resolved`.
- `virtualisation.docker.enable`.
- `services.tailscale.enable`.
- `services.printing` (cups) + `services.avahi` with `nssmdns4`.
- `services.openssh.enable` (password auth decided per host).

### modules/packages.nix
Translated from `automated_install.py` `PACKAGES` and the README. Arch-only
items dropped: base-devel, stow, yay, asdf-vm, packer.nvim.

- CLI: git, ghostty, foot, atuin, bat, btop, eza, fd, fzf, jq, neovim,
  starship, silver-searcher, tig, tmux, tree-sitter, wget, unzip, htop, nnn,
  inetutils, dnsutils (bind), keychain, screenfetch, restic, brightnessctl, impala.
- Wayland: fuzzel, grim, slurp, swappy, satty, wayfreeze, swaybg, swayidle,
  swaylock-effects, swaynotificationcenter, swayosd, waybar, wl-clipboard,
  wlsunset, playerctl, pavucontrol, noctalia.
- Dev: docker-buildx, docker-compose, kubernetes-helm, k9s, awscli2, bun,
  gh, go, mise, nodejs, pnpm.
- Apps (unfree where applicable): google-chrome, slack, spotify, obsidian,
  pcmanfm, system-config-printer.

Exact attribute names are verified with `nix eval` during implementation; any
missing package is dropped and listed in the README rather than blocking.

### home/default.nix (applied to both users)
- **Dotfile links.** The `dotfiles` flake input
  (`git+file:///home/grant-work/dotfiles`, `flake = false`) is read only to
  enumerate tracked files under `base/`. For each file, `home.file.<path>.source
  = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/base/<path>"`.
  One symlink per file (equivalent to `stow --no-folding`).
- **Exclusions list** in this module; initially:
  `.config/systemd/user/graphical-session.target.wants/noctalia.service`.
  Paths later converted to native Home Manager config are added here.
- **Noctalia user service** `systemd.user.services.noctalia`: mirrors the
  dotfiles unit (`PartOf`/`After=graphical-session.target`,
  `StartLimitIntervalSec=0`, `ExecStart=${pkgs.noctalia}/bin/noctalia`,
  `Restart=on-failure`, `RestartSec=1`, `WantedBy=graphical-session.target`).
  The dotfiles' `start_noctalia` script continues to restart it after exporting
  the sway environment.
- **Theme symlink** via `home.activation`: create
  `~/.config/themes/current -> kanagawa` only if it does not exist.
- `home.stateVersion` set to match the system.

### hosts/vm/default.nix
- `networking.hostName = "nixos-vm"`.
- `users.users.{grant,grant-work}.initialPassword = "changeme"`.
- `services.openssh.settings.PasswordAuthentication = true`.
- `virtualisation.vmVariant`:
  - `memorySize = 8192`, `cores = 8`, disk image persisted (default
    `./nixos.qcow2`).
  - `qemu.options`: `-device virtio-vga-gl`, `-display gtk,gl=on,show-cursor=on`,
    `-device virtio-tablet-pci`.
  - `forwardPorts`: host 2222 → guest 22.
  - `sharedDirectories`: host `/home/grant-work/dotfiles` mounted read-write at
    `/home/grant/dotfiles` and `/home/grant-work/dotfiles`.

## Data flow

- Build time: flake inputs (nixpkgs, home-manager, dotfiles file list) →
  system closure + VM runner script.
- Run time: host `~/dotfiles` → 9p share → `~/dotfiles` in each VM home →
  per-file symlinks in `~`. Edits to existing files appear instantly.
- New dotfiles: commit in `~/dotfiles` → `nix flake update dotfiles` → rebuild
  → new symlinks created.

## Known gaps (accepted for this milestone)

| Item | Effect in VM |
|---|---|
| Ghostty may need OpenGL 4.3 that virgl can't provide | `foot` installed as fallback |
| `sway/scripts/startup` runs `/usr/lib/xfce-polkit/xfce-polkit` | No graphical polkit prompts; terminal sudo works |
| `sway/config` uses `/usr/bin/brightnessctl` | No-op (no backlight in VM) |
| Monitor `output` lines target laptop panels | sway picks the VM display mode |
| `.zshenv` adds `/opt/homebrew`, asdf shims to PATH | Harmless |
| 343 MB themes copied into store per dotfiles update | Disk use; reclaim with `nix-collect-garbage` |
| Docker on the host sets FORWARD policy DROP | Not relevant: build-vm uses QEMU user networking, not libvirt |

Fixing the Arch paths in the dotfiles (call binaries by name) is a follow-up on
a dotfiles branch, with approval.

## Verification

1. `nix flake check` passes.
2. VM build succeeds.
3. Boot the VM; over `ssh -p 2222 grant@localhost`:
   - `systemctl --failed` is empty;
   - greetd, docker, NetworkManager, tailscaled, sshd are active;
   - for both users, sample links (e.g. `~/.zshrc`, `~/.config/sway/config`)
     resolve into `~/dotfiles/base/`, and `~/.config/themes/current` exists;
   - `getent passwd` shows zsh for both users;
   - `docker run --rm hello-world` succeeds (also proves guest internet).
4. User logs in at tuigreet and confirms swayfx, noctalia, and a terminal;
   sway/noctalia logs watched over SSH meanwhile.

## Deviations (recorded during planning)

1. Noctalia's user service comes from the nixpkgs NixOS module
   `programs.noctalia.systemd.enable` (in `modules/desktop.nix`), plus
   `StartLimitIntervalSec=0` and `RestartSec=1`, instead of a Home Manager unit.
2. The host's `~/dotfiles` is mounted once at `/mnt/dotfiles` (virtiofs); each VM
   user's `~/dotfiles` is a Home Manager symlink to it.
3. `silver-searcher` was removed from nixpkgs; `silver-searcher-ng` (`ag`) replaces it.
4. Also excluded from linking: `.config/systemd/user/noctalia.service` and
   `.local/share/applications/slack.desktop` (both exec `/usr/bin/...`).
5. `docker-buildx` is dropped as a package; nixpkgs `docker` bundles buildx and compose.
6. SSH password auth is enabled only in `virtualisation.vmVariant`.
7. Verification is automated as a NixOS VM test (`checks.x86_64-linux.vm`) plus a
   manual boot of the real VM for networking and the graphical session.
