# NixOS on the Zenbook (and the config moving into ~/dotfiles) — Design

Date: 2026-12-05
Status: Approved in conversation; awaiting written-spec review
Builds on: `2026-12-05-nixos-vm-design.md` (the VM milestone, merged in
`~/local_code/nixos` at `3ad6d3d`)

## Goal

Install NixOS on a spare **ASUS Zenbook S 13 OLED (UM5302TA, Ryzen 7 6800U,
Radeon 680M)**, wiping its disk, using the same flake that builds the VM. As part
of this, the NixOS config moves from `~/local_code/nixos` into the `~/dotfiles`
repo (`github.com/gammons/dotfiles`), next to `base/`.

### Success criteria

- `~/dotfiles` on branch `nixos` contains the flake; the existing VM test still
  passes there, with no `dotfiles` flake input.
- Stow/Arch keep working from the same repo with no behavior change.
- `nixosConfigurations.zenbook` builds on this machine, and an automated
  disk-layout test boots the exact Zenbook disk layout in a VM and passes.
- The Zenbook boots: LUKS passphrase → tuigreet → swayfx + noctalia, for both
  `grant` and `grant-work`, with dotfiles linked from each user's `~/dotfiles`.
- On the Zenbook: Wi-Fi, sound and volume keys, brightness keys, Bluetooth,
  noctalia power profiles, Docker, and a nix-ld binary all work; hibernate
  resumes; closing the lid uses suspend-then-hibernate (2h).
- The Zenbook can be updated from this machine with
  `nixos-rebuild switch --flake .#zenbook --target-host root@<zenbook>`.

### Out of scope

- Secure Boot (lanzaboote). It's off in BIOS; hibernation stays simple.
- Fingerprint, thinkfan, CachyOS kernel, amdgpu forced-performance udev rule:
  revisit only if the Zenbook needs them (it is not the Framework/ThinkPad).
- Converting dotfiles to native Home Manager options.
- `hopper` (nixpkgs has v5; the user's license is for `hopper4`) and
  `antigravity` (nixpkgs' package may not be the user's `antigravity-cli`):
  left out until confirmed.
- Tools not in nixpkgs (`vercel`, `paperclipai`, `greptile`, `claude` in
  `~/.local/bin`, `cli-proxy-api`, `grok-bot`): stay user-installed, made
  runnable by nix-ld.

## Decisions

| Topic | Decision |
|---|---|
| Repo | Flake at the root of `~/dotfiles`, on branch `nixos`; history of `~/local_code/nixos` brought in by subtree merge |
| Install | nixos-anywhere over SSH from this machine |
| Disk | GPT: 1 GiB ESP + LUKS (`crypted`) → btrfs subvolumes `/root`, `/home`, `/nix`, `/swap` |
| Kernel | `linuxPackages_latest` |
| Bootloader | systemd-boot |
| Sleep | Lid → suspend-then-hibernate, `HibernateDelaySec=2h`; swap file sized to RAM; zram swap too |
| Power | power-profiles-daemon (noctalia's power widget), not TLP |
| Secrets | No passwords in the public repo; root SSH key-only; user passwords set interactively after first boot |

## 1. Moving the config into ~/dotfiles

Layout on branch `nixos`:

```
~/dotfiles/
├── base/                       unchanged; still what stow links on Arch
├── flake.nix  flake.lock
├── hosts/vm/                   from ~/local_code/nixos
├── hosts/zenbook/              new (section 2)
├── modules/  home/  tests/     from ~/local_code/nixos
└── docs/superpowers/{specs,plans}/   VM spec + plan join the existing docs
```

- `~/local_code/nixos` history is brought in with a subtree-style merge, so its
  commits stay in `~/dotfiles` history.
- The `dotfiles` flake input is removed. `home/default.nix` enumerates files
  from the flake's own `base/` (`../base`); link targets stay
  `${config.home.homeDirectory}/dotfiles/base/<path>` (live repo).
- Adding a dotfile becomes: commit, then rebuild (flakes only see tracked files).
- The VM's README content becomes a "NixOS" section of `~/dotfiles/README.md`
  (VM workflow, launcher, known gaps).
- **`~/dotfiles` is the live repo Arch links to.** Every change on `nixos` that
  touches `base/` takes effect on Arch immediately, so `base/` changes are
  limited to the two Arch-safe edits in section 4.
- `~/local_code/nixos` is retired; deleting it needs the user's OK.
- Cost carried over: each build copies the whole repo (including ~343 MB of
  themes) into the store.

## 2. The Zenbook host

Files: `hosts/zenbook/default.nix`, `hosts/zenbook/disk.nix` (disko),
`hosts/zenbook/hardware-configuration.nix` (placeholder until nixos-anywhere
generates it). New flake inputs: `disko`, `nixos-hardware` (both following
`nixpkgs` where supported). New output: `nixosConfigurations.zenbook` =
shared modules + `hosts/zenbook`.

### Disk (`disk.nix`)

- Disk device: `/dev/nvme0n1` (confirmed from the installer before install).
- `ESP`: 1 GiB, vfat, `/boot`, `umask=0077`.
- `luks`: rest of disk; name `crypted`; `allowDiscards = true`; passphrase via
  `passwordFile = "/tmp/secret.key"` at install time only (prompted at boot).
- btrfs inside LUKS (`-f`), subvolumes:
  - `/root` → `/`, `/home` → `/home`, `/nix` → `/nix`, all
    `compress=zstd,noatime`.
  - `/swap` → `/.swapvol`, `swap.swapfile.size` = RAM size (expected 16G;
    confirmed from the installer).

### Boot and hardware

- `boot.loader.systemd-boot.enable`, `boot.loader.efi.canTouchEfiVariables`.
- `boot.kernelPackages = pkgs.linuxPackages_latest`.
- `networking.hostName = "zenbook"`.
- nixos-hardware: `common-cpu-amd`, `common-cpu-amd-pstate`, `common-gpu-amd`,
  `common-pc-laptop`, `common-pc-ssd`. (No UM5302 module exists; the UM6702
  module is these same pieces plus Nvidia.)
- `hardware.enableRedistributableFirmware`, `services.fwupd.enable`,
  `hardware.bluetooth.enable`, `services.power-profiles-daemon.enable`
  (`common-pc-laptop` turns TLP off when power-profiles-daemon is on).
- `zramSwap.enable` (higher priority than the swap file).

### Sleep

- `services.logind` lid switch (on battery and external power) →
  `suspend-then-hibernate`; `HibernateDelaySec=2h` in systemd sleep settings.
- `boot.resumeDevice = "/dev/mapper/crypted"`; `resume_offset=<N>` kernel
  parameter added after install, from
  `btrfs inspect-internal map-swapfile -r /.swapvol/swapfile`.
- Swap file and hibernation image are inside LUKS, so both are encrypted.

### Users and access

- Users `grant` and `grant-work` from `modules/base.nix`; no passwords in the
  repo (no `initialPassword` on this host).
- `users.users.root.openssh.authorizedKeys.keys` = this machine's
  `~/.ssh/id_rsa.pub`.
- sshd: `PasswordAuthentication = false`, `PermitRootLogin = "prohibit-password"`.
- After first boot the user runs, on this machine,
  `sudo -u grant-work ssh -t root@<zenbook> 'passwd grant && passwd grant-work'`.

## 3. Install day

Before touching the laptop (all on this machine):

1. VM test passes after the move (`checks.x86_64-linux.vm`).
2. `nixosConfigurations.zenbook` toplevel builds.
3. Disk-layout test (`checks.x86_64-linux.zenbook-disk`): boots the Zenbook's
   disko layout in a VM with a test key, and asserts LUKS opened as `crypted`,
   subvolumes mounted at `/`, `/home`, `/nix`, swap file active, zram active,
   logind lid action and `HibernateDelaySec` set, resume device configured.

On the day:

1. User: write the NixOS minimal ISO to USB; in BIOS (F2) disable Secure Boot;
   boot the USB; `nmtui` for Wi-Fi; `sudo passwd root`; report `ip a`.
2. Assistant (SSH): confirm disk device, RAM size, Wi-Fi chip, fingerprint
   reader; adjust `disk.nix` and commit if anything differs.
3. User: write the chosen LUKS passphrase into a file readable only by
   `grant-work` (exact one-liner given on the day). It is never committed or
   printed and is deleted after install.
4. Assistant: `nixos-anywhere --flake .#zenbook --disk-encryption-keys
   /tmp/secret.key <keyfile> --generate-hardware-config nixos-generate-config
   ./hosts/zenbook/hardware-configuration.nix root@<ip>`; commit the generated
   hardware file.
5. User: reboot, unlock LUKS, reach tuigreet; set both passwords with the
   command from section 2.
6. Assistant: clone `~/dotfiles` (branch `nixos`) for both users on the laptop;
   read the resume offset; commit it; deploy with
   `nixos-rebuild switch --flake .#zenbook --target-host root@<ip>`.

## 4. Package additions and hardware fixes

### Shared modules (all hosts, including the VM)

Added to `modules/packages.nix` (attribute names verified with `nix eval`
during implementation):

- CLI/dev: kubectl, terraform, google-cloud-sdk, dotnet-sdk, postgresql, mosh,
  csvlens, vhs, wtype, rsync, zip, nfs-utils.
- AI/CLI: opencode, claude-code, doppler, render-cli, agent-browser.
- Hardware/diagnostics: powertop, ddcutil, i2c-tools, lshw, dmidecode, libinput.
- Desktop: kitty, cameractrls, orca-slicer, paseo, spotifast, handy (the sway
  config autostarts `handy`).

NixOS modules rather than plain packages:

- `programs.steam.enable` (32-bit graphics).
- `programs.thunar.enable` + `services.tumbler.enable` + `services.gvfs.enable`.
- `programs.localsend.enable` (opens its firewall port).
- `programs.gpu-screen-recorder.enable` (capability wrapper).
- `programs.nix-ld.enable` with common libraries, so `~/.local/bin` tools, npm
  globals and mise-built runtimes run.
- Polkit agent: `polkit_gnome` as a systemd user service bound to
  `graphical-session.target` (the dotfiles' xfce-polkit path is Arch-only).

### Zenbook only

- `virtualisation.libvirtd.enable`, `programs.virt-manager.enable`; both users
  in `libvirtd`.

### Dotfiles edits (on `nixos`, Arch-safe)

1. `base/.config/sway/scripts/lid_down`: `systemctl suspend` →
   `systemctl suspend-then-hibernate || systemctl suspend`. On Arch the first
   fails (swap too small to hibernate) and falls back to plain suspend.
2. `base/.config/sway/config`: `/usr/bin/brightnessctl` → `brightnessctl`
   (on PATH on both systems).

### On-laptop checklist

- LUKS prompt → tuigreet → swayfx + noctalia, for both users.
- Wi-Fi (NetworkManager/impala), sound and volume keys, brightness keys,
  Bluetooth, noctalia power-profile switching.
- `systemctl hibernate` resumes; `loginctl`/logind reports
  `HandleLidSwitch=suspend-then-hibernate`; closing the lid suspends.
- `docker run --rm hello-world`; one nix-ld binary (e.g. `~/.local/bin/claude`)
  starts.

## Risks

| Risk | Mitigation |
|---|---|
| Wrong disk device wipes the wrong disk | Only one internal disk; confirmed over SSH before install |
| Disk layout or LUKS config wrong | Disk-layout VM test before install |
| Hibernate fails to resume on encrypted btrfs swap file | `resume_offset` read from the real file; `systemctl hibernate` tested on the laptop before relying on the lid |
| Live `~/dotfiles` edits affect Arch | Only the two Arch-safe edits touch `base/` |
| nixos-hardware/disko pull a second nixpkgs | Use `inputs.nixpkgs.follows` where the input supports it |
