# Noctalia Greeter + Side-by-Side Sessions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Noctalia Greeter replaces tuigreet, and a second login screen on VT 2 plus a lock-and-switch shortcut lets `grant` and `grant-work` stay logged in side by side.

**Architecture:** Stage 1 swaps the greetd greeter in the shared desktop module. Stage 2 (Zenbook only) adds a hand-rolled second greetd unit on VT 2, and two sway scripts: one that locks and switches to the other user's session, one that locks a session when it stops being the active one.

**Tech Stack:** NixOS (greetd, logind, noctalia-greeter module), sway scripts in bash + jq, NixOS tests.

**Spec:** `docs/superpowers/specs/2026-12-11-noctalia-greeter-design.md`

## Global Constraints

- Users: `config.my.users` = `grant`, `grant-work`. Greeter user: `greeter`.
- Sway session `Name=Sway` (from `sessionData.desktops/share/wayland-sessions/sway.desktop`).
- Greeter command must set `XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share`.
- Cursor: `pkgs.phinger-cursors`, `phinger-cursors-dark`, size 24.
- Greeter PAM: unchanged (`greetd` substacks `login`; `login.fprintAuth = false`). The existing zenbook-config fingerprint checks must keep passing.
- Stage 1 in `modules/desktop.nix`; stage 2 Zenbook-only (`hosts/zenbook/`) plus scripts in `base/.config/sway/` (shared dotfiles; must be harmless on Arch and in the VM).
- Lock: `noctalia msg session lock`. Switch shortcut: `Mod4+Shift+u` (free in `base/.config/sway/config`).
- Scripts use `#!/usr/bin/env bash` (`tests/lid-scripts.nix` rejects `#!/bin/bash` in that directory).
- The agent can't `sudo` on the Zenbook: each stage ends with a commit and a checklist for Grant.

## Review Focus

- Returning to a session switched away from: it must show the lock screen, not a frame of the unlocked desktop. `switch_user` waits for logind `LockedHint=yes` (max 2 s) before activating; tested in Task 3.
- `switch_user` run when the other user isn't logged in: goes to the other VT's greeter (VT 2 from VT 1, VT 1 from VT 2), not an error; tested in Task 3.
- VT 2 getting a text getty instead of the greeter (logind autovt): `autovt@tty2` must be masked; checked in Task 2.
- The VT 2 greeter stealing the screen at boot: `switch = false`; checked in Task 2.
- Logging out of one session while the other runs: that VT's greetd restarts its greeter; covered by greetd's design, verified on Grant's checklist.

---

### Task 1: Stage 1 — Noctalia Greeter on VT 1

**Files:**
- Modify: `modules/desktop.nix` (the `services.greetd` block and the tuigreet tmpfiles rule)
- Test: `tests/vm.py` (subtest "desktop: greetd, swayfx, …"), `tests/zenbook-config.nix`

**Interfaces:**
- Produces: `config.services.greetd.settings.default_session.command` (string, starts with `env XDG_DATA_DIRS=…/share `, ends with `noctalia-greeter-session`), reused verbatim by Task 2.

- [ ] **Step 1: Failing tests**

`tests/vm.py`, replace the tuigreet assertions in the desktop subtest:
```python
greetd_cfg = machine.succeed(f"cat {greetd_toml}")
assert "noctalia-greeter-session" in greetd_cfg and "tuigreet" not in greetd_cfg, greetd_cfg
data_dirs = re.search(r"XDG_DATA_DIRS=(\S+)", greetd_cfg).group(1)
machine.succeed(f"env XDG_DATA_DIRS={data_dirs} noctalia-greeter sessions | grep -qx Sway")
machine.succeed('[ "$(stat -c %U /var/lib/noctalia-greeter)" = greeter ]')
toml = machine.succeed("cat /var/lib/noctalia-greeter/greeter.toml")
assert 'default = "Sway"' in toml and "phinger-cursors-dark" in toml and "size = 24" in toml, toml
```
(add `import re` at the top). `tests/zenbook-config.nix`:
```nix
{ ok = c.services.displayManager.noctalia-greeter.enable; msg = "Noctalia Greeter"; }
{ ok = lib.hasInfix "XDG_DATA_DIRS=${c.services.displayManager.sessionData.desktops}/share" c.services.greetd.settings.default_session.command; msg = "greeter sees NixOS sessions"; }
```

- [ ] **Step 2: Run, expect FAIL**

Run: `nix build .#checks.x86_64-linux.zenbook-config` → fails on both messages.
Run: `nix build -L .#checks.x86_64-linux.vm` → fails at the `noctalia-greeter-session` assertion.

- [ ] **Step 3: Implement in `modules/desktop.nix`**

Remove the tuigreet `default_session` and the `/var/cache/tuigreet` tmpfiles rule. Enable `services.displayManager.noctalia-greeter` with `settings.session.default = "Sway"`, `settings.cursor.size = 24`, `cursorTheme = { package = pkgs.phinger-cursors; name = "phinger-cursors-dark"; }`. Set `services.greetd.settings.default_session = { user = "greeter"; command = "env XDG_DATA_DIRS=<desktops>/share <noctalia-greeter-session>"; }` (overrides the module's mkDefault).

- [ ] **Step 4: Run, expect PASS**

Both commands from Step 2 succeed; `nix flake check` → `all checks passed!`.

- [ ] **Step 5: Commit**

`git commit -m "desktop: Noctalia Greeter replaces tuigreet"` (desktop.nix, vm.py, zenbook-config.nix).

- [ ] **Step 6: Stop for Grant's stage 1 check**

Hand Grant: rebuild; reboot; greeter shows on the laptop panel with both users and Phinger cursor; log in as each user → sway; log out → greeter returns. Recovery if it fails: Ctrl+Alt+F3, log in, `sudo nixos-rebuild switch --rollback`. Continue to Task 2 only after he confirms.

### Task 2: Second greetd on VT 2 (Zenbook)

**Files:**
- Create: `hosts/zenbook/greeter-vt2.nix` (imported from `hosts/zenbook/default.nix`)
- Test: `tests/zenbook-config.nix`

**Interfaces:**
- Consumes: Task 1's `default_session` (command + user).
- Produces: system unit `greetd-vt2.service`.

- [ ] **Step 1: Failing checks** in `tests/zenbook-config.nix` (with `vt2 = c.systemd.services.greetd-vt2 or { };`):
```nix
{ ok = vt2 != { } && lib.elem "graphical.target" vt2.wantedBy; msg = "greetd-vt2 enabled"; }
{ ok = lib.elem "getty@tty2.service" (vt2.conflicts or [ ]); msg = "greetd-vt2 conflicts with getty@tty2"; }
{ ok = !(c.systemd.services."autovt@tty2".enable or true); msg = "autovt@tty2 masked"; }
```
plus a check that reads the TOML named in `vt2.serviceConfig.ExecStart` (`builtins.readFile`, or build it with `pkgs.formats.toml`'s output and parse with `lib.importTOML`) has `terminal.vt == 2`, `terminal.switch == false`, and `default_session == c.services.greetd.settings.default_session`.

- [ ] **Step 2: Run, expect FAIL** — `nix build .#checks.x86_64-linux.zenbook-config` lists the new messages.

- [ ] **Step 3: Implement `hosts/zenbook/greeter-vt2.nix`**

Unit modelled on NixOS's `greetd.service` (copy its `serviceConfig` and ordering, with tty1 → tty2): `ExecStart = "${config.services.greetd.package}/bin/greetd --config <toml>"`, the TOML being `services.greetd.settings` with `terminal = { vt = 2; switch = false; }`. `conflicts`/`after` `getty@tty2.service`; `wantedBy = [ "graphical.target" ]`. Mask `autovt@tty2` (`systemd.services."autovt@tty2".enable = false`; verify the built system has `/etc/systemd/system/autovt@tty2.service -> /dev/null`, else use a mask that does).

- [ ] **Step 4: Run, expect PASS**; `nix flake check` passes.

- [ ] **Step 5: Commit** — `git commit -m "zenbook: second greetd login screen on VT 2"`.

### Task 3: Switch shortcut and lock-on-leave

**Files:**
- Create: `base/.config/sway/scripts/switch_user`, `base/.config/sway/scripts/lock_on_leave`
- Modify: `base/.config/sway/config` (binding + exec), `flake.nix` (check entry)
- Test: `tests/user-switch.nix` (new, `pkgs.runCommand`, stub commands on PATH, like `tests/lid-scripts.nix`)

**Interfaces:**
- `switch_user` (no args; env `USER`, `XDG_SESSION_ID`, `XDG_VTNR`): picks the first session from `loginctl list-sessions --json=short` with `seat == "seat0"`, `class == "user"`, `user != $USER`. Always runs `noctalia msg session lock`, then polls `loginctl show-session $XDG_SESSION_ID -p LockedHint --value` until `yes` (every 0.1 s, give up after 2 s), then either `loginctl activate <id>` or, with no such session, `busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 org.freedesktop.login1.Seat SwitchTo u <vt>` where `<vt>` is 1 if `XDG_VTNR` is 2, else 2.
- `lock_on_leave` (no args; env `XDG_SESSION_ID`): loops forever, reading `loginctl show-session $XDG_SESSION_ID -p Active --value` once per `sleep 1`; on a `yes` → `no` transition runs `noctalia msg session lock` once.
- Sway: `bindsym Mod4+Shift+u exec ~/.config/sway/scripts/switch_user`; `exec ~/.config/sway/scripts/lock_on_leave` (plain `exec`, so reloads don't stack copies).

- [ ] **Step 1: Failing test `tests/user-switch.nix`** — stubs log calls to `$CALLS`; `loginctl` stub serves `list-sessions` from `$SESSIONS` JSON and `show-session` values from a queue file; `sleep` stub counts calls (for `lock_on_leave`, exits the script after N iterations).
  - `other user logged in`: sessions `[{session:"3",user:"grant",seat:"seat0",class:"user"},{session:"7",user:"grant-work",seat:"seat0",class:"user"}]`, USER=grant → calls in order: `noctalia msg session lock`, then `loginctl activate 7`; no `busctl`.
  - `waits for the lock`: LockedHint queue `no no yes` → `loginctl activate 7` appears after the third `show-session` call.
  - `other user not logged in`, XDG_VTNR=1 → lock, then `busctl … SwitchTo u 2`; XDG_VTNR=2 → `SwitchTo u 1`.
  - `ignores greeter and manager sessions`: only other session is `class:"greeter"` or seatless → takes the greeter path.
  - `lock_on_leave`: Active queue `yes yes no no yes no` → exactly two `noctalia msg session lock` calls.
  - `binding`: `base/.config/sway/config` contains `bindsym Mod4+Shift+u exec ~/.config/sway/scripts/switch_user` and `exec ~/.config/sway/scripts/lock_on_leave`.

- [ ] **Step 2: Run, expect FAIL** — `git add -N tests/user-switch.nix`; `nix build -L .#checks.x86_64-linux.user-switch` fails (scripts missing).

- [ ] **Step 3: Implement both scripts and the sway lines.**

- [ ] **Step 4: Run, expect PASS**; `nix flake check` passes (lid-scripts too).

- [ ] **Step 5: Commit** — `git commit -m "sway: Super+Shift+U locks and switches user; lock sessions that lose the screen"`.

- [ ] **Step 6: Grant's stage 2 checklist**

Rebuild. As grant on VT 1: Super+Shift+U → VT 2 greeter; log in as grant-work. Super+Shift+U → grant's lock screen (no desktop flash), unlock. Super+Shift+U again → grant-work's lock screen. Ctrl+Alt+F1/F2 → each side shows its lock screen. Play audio in one, switch, note what happens. Log out of grant-work → VT 2 greeter returns; grant unaffected. If unreliable: revert Tasks 2–3's commits, keep stage 1.
