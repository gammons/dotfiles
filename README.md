# nixos

NixOS configuration ported from `~/dotfiles`. For now it builds a VM
(`hosts/vm`); real hardware hosts will reuse `modules/` and `home/`.

## Layout

- `flake.nix`: inputs, `nixosConfigurations.vm`, the `vm` launcher, and the VM test `checks.x86_64-linux.vm`
- `hosts/vm/`: VM-only settings (passwords, graphics, the `~/dotfiles` share)
- `modules/`: shared system config (base, services, packages, desktop, Home Manager wiring)
- `home/default.nix`: per-user config; links every file in `~/dotfiles/base` into `~`
- `tests/vm.py`: automated checks run inside a throwaway VM

## Build and run the VM

```bash
nix run .#vm
# or: nix build .#vm && ./result/bin/run-vm
```

`.#vm` wraps the VM runner so QEMU uses nixpkgs' mesa. Nix-built QEMU can't load
Arch's GL drivers, and without this the 3D display fails with `gbm_create_device failed`.

- Log in at tuigreet as `grant` or `grant-work` (password `changeme`).
- SSH from the host: `ssh -p 2222 grant@localhost`.
- The VM disk is `./nixos-vm.qcow2` in the directory you launch from. Delete it to
  start from a clean disk.
- The launching user's `~/dotfiles` (or `$DOTFILES_DIR`) appears in the VM as
  `~/dotfiles`, shared live. Edit on the host; existing files update immediately.
  Files keep the host owner's uid, so they belong to the matching VM user.
- Home folders on this laptop are private, so another host user can't run
  `nix run` on this repo. They can run the built launcher directly from the store:
  `nix build .#vm --print-out-paths` prints `/nix/store/...-run-vm`; run
  `<that path>/bin/run-vm` from a directory they own.
- Headless (no window): `QEMU_OPTS="-display egl-headless" nix run .#vm`.

## Run the tests

```bash
nix build .#checks.x86_64-linux.vm -L --no-link
```

## Adding a dotfile

Commit it in `~/dotfiles`, then:

```bash
nix flake update dotfiles
nix build .#vm
```

To stop linking a file (e.g. to manage it with Home Manager), add it to `excluded`
in `home/default.nix`.

## Known gaps in the VM

- Ghostty may not start if the virtual GPU lacks OpenGL 4.3. Use `foot`.
- `.zshrc` runs keychain for `id_rsa`, which the VM doesn't have, so every shell
  prints a keychain warning.
- `sway/scripts/startup` runs `/usr/lib/xfce-polkit/xfce-polkit`, which doesn't
  exist, so there are no graphical polkit prompts. `sudo` works.
- `sway/config` uses `/usr/bin/brightnessctl`, which does nothing here.
- Monitor `output` lines target the laptop panels; sway picks the VM's mode.
- Each `nix flake update dotfiles` copies the repo (including themes) into the
  store. Reclaim the space with `nix-collect-garbage -d`.
