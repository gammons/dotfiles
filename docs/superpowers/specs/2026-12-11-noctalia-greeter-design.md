# Noctalia Greeter with two side-by-side sessions — design

## Intent

Grant keeps his personal (`grant`) and work (`grant-work`) profiles strictly
separate and switches between them often. Today the login screen is tuigreet
(text) on greetd, and switching means logging out. He wants:

1. a nice, minimal, graphical login screen that matches his Noctalia desktop;
2. both sessions open at once, each locked when not on screen, with a quick
   switch between them.

He has tried (2) before and had trouble, details forgotten; it's welcome but
not essential, so (1) must stand on its own if (2) is backed out.

## Goals

- Noctalia Greeter replaces tuigreet as the login screen on VT 1.
- A second login screen on VT 2, so a second user can log in while the first
  session keeps running.
- A sway shortcut that locks the current session and switches to the other
  user's session (or to the VT 2 login screen if the other user isn't logged in).
- Ctrl+Alt+F1 / F2 keep working as the manual way to switch.

## Non-goals

- Fingerprint at the login screen (decided earlier: greetd keeps the password so
  gnome-keyring unlocks; `security.pam.services.login.fprintAuth = false`, and
  greetd's auth substacks `login`).
- Appearance sync from Noctalia to the greeter (optional, later).
- More than two concurrent sessions, or the same user logged in twice.
- Fixing audio/Bluetooth following the active session (see Risks); observe first.

## Anti-goals

- Getting locked out: a broken greeter must not leave the machine without a way
  to log in. The VT 1 greeter is the existing, NixOS-managed greetd service.
- An unlocked session reachable by Ctrl+Alt+Fn: a session not on screen must be
  locked.

## Constraints and facts (checked on the Zenbook, 2026-12-11)

- nixpkgs provides `services.displayManager.noctalia-greeter` (greeter 1.7.1)
  with options `enable`, `package`, `extraArgs`, `settings` (→
  `/var/lib/noctalia-greeter/greeter.toml`), `cursorTheme.{package,name}`,
  `passwordlessSyncUsers`. It sets `services.greetd.settings.default_session.command`
  (mkDefault) to `noctalia-greeter-session <extraArgs>` and enables
  accounts-daemon.
- That nixpkgs module does **not** set `XDG_DATA_DIRS`; upstream's own module
  prefixes the command with
  `XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share`.
  The greeter finds sessions in `$XDG_DATA_DIRS/wayland-sessions`. On this
  system `sessionData.desktops` contains `share/wayland-sessions/sway.desktop`
  (from swayfx 0.6.1) and `/run/current-system/sw/share/wayland-sessions` does
  not exist.
- `modules/desktop.nix` currently sets
  `services.greetd.settings.default_session = { command = tuigreet --time --remember --cmd sway; user = "greeter"; }`
  and a tmpfiles rule for `/var/cache/tuigreet`. greetd runs on VT 1.
- Users come from `config.my.users` (`grant`, `grant-work`).
- logind: `org.freedesktop.login1.chvt` is `allow_active = yes`, so the active
  session can `loginctl activate <other-session>` without a password.
- Lock screen is noctalia (`noctalia msg session lock`); it authenticates
  against PAM `login`.
- Cursor: Phinger (`phinger-cursors`, `phinger-cursors-dark`, size 24).
- Laptop panel `eDP-1`, 3840x2400, sway scale 1.5.
- greetd runs one session at a time per instance; a second instance on VT 2 needs
  `greetd --vt 2` (or a config with `[terminal] vt = 2`) and must not share the
  VT with `getty@tty2` (logind autovt spawns it on switch).

## Approaches

1. **Noctalia Greeter on two greetd instances (chosen).** VT 1: NixOS's greetd
   service with Noctalia Greeter. VT 2: an extra systemd service running a second
   greetd with the same greeter. A sway shortcut locks and switches.
   Matches both goals; custom second instance and device-handoff rough edges.
2. **Noctalia Greeter, one session at a time.** Simple, uses the module as is,
   but drops "both open". It is stage 1 of approach 1.
3. **GDM.** Built-in user switching, but pulls in much of GNOME and doesn't look
   like Noctalia. Fallback only if approach 1 proves unreliable.

## Design

Built in two stages; stage 1 is shippable on its own.

### Stage 1 — Noctalia Greeter on VT 1 (`modules/desktop.nix`)

- Remove the tuigreet `default_session` and the `/var/cache/tuigreet` tmpfiles
  rule.
- `services.displayManager.noctalia-greeter.enable = true;`
- The greeter must list sway: make the greetd command run the greeter with
  `XDG_DATA_DIRS=${sessionData.desktops}/share`, as upstream does.
- Default session: sway (`[session].default = "Sway"`, matching `Name=` in
  `sway.desktop` — builder confirms the exact name).
- Cursor: `cursorTheme = { package = pkgs.phinger-cursors; name = "phinger-cursors-dark"; }`,
  size 24.
- No default user: the greeter opens on the user picker (both users equal).
- Keep `user = "greeter"`.

### Stage 2 — second login screen and switching

- **Second greetd on VT 2:** a systemd system service (e.g. `greetd-vt2`) running
  greetd with its own config file: `[terminal] vt = 2`, `switch = false` (don't
  steal the screen at boot), same `default_session` command and user as VT 1.
  `Conflicts=getty@tty2.service`, `After=getty@tty2.service`, wanted by
  `graphical.target`. It uses the `greetd` PAM service (same as VT 1).
  Both greeters share `/var/lib/noctalia-greeter` (same `greeter` user).
- **Switch shortcut:** a script in `base/.config/sway/scripts/` bound in the sway
  config (key: builder's call, avoid existing bindings; propose `$mod+Shift+u`).
  It finds a logind session on seat0 belonging to the other user (`grant` ↔
  `grant-work`). If found: lock this session (`noctalia msg session lock`), then
  `loginctl activate <id>`. If not found: lock, then switch to VT 2's greeter
  (`loginctl` can't activate a greeter session it can't see; use whichever of
  `chvt 2` via an allowed path or activating the greeter's logind session works
  without a password — builder verifies).
- **Manual switching (Ctrl+Alt+F1/F2):** leaving a session this way doesn't lock
  it. noctalia should lock when its session becomes inactive; if it doesn't,
  lock from a small user service watching logind's `Active` property for the
  session. Builder checks noctalia's behaviour first.

## Risks

- Audio, camera and other `uaccess` devices follow the active session; the
  background session loses them. A Bluetooth headset may stay with whichever
  user's PipeWire connected it. Accept for now; note what happens.
- Two wlroots compositors on two VTs hand the GPU over through logind; a black
  screen on switching back is a known class of bug. Stage 1 doesn't depend on
  stage 2, so stage 2 can be removed.
- A greeter that fails to start leaves VT 1 with no graphical login. Recovery:
  Ctrl+Alt+F3 text console, or SSH (keys are set up for root).

## Scope, verification and done (settled after the builder check)

- **Where it lives.** Stage 1 goes in `modules/desktop.nix` (shared by the
  Zenbook and the test VM), so the VM test covers it. Stage 2 is Zenbook-only:
  the VT 2 greetd service in `hosts/zenbook/` (its own file), the switch script
  and key binding in `base/.config/sway/`. The VM and its test don't get a second
  greetd. *(Builder-check call: keeps the automated VM test about things it can
  actually exercise.)*
- **Who verifies on hardware.** The agent can't run `sudo` on the Zenbook, so it
  can't deploy. Its deliverable per stage is: passing checks, commits, and a
  short hands-on checklist. Grant rebuilds and runs the checklist; failures come
  back as bugs. Each stage is its own commit so it can be reverted alone.
- **Done.** Stage 1 is done when Grant can log in through Noctalia Greeter into
  sway with the right cursor. Stage 2 is done when both sessions stay open and
  switch both ways with the shortcut and with Ctrl+Alt+F1/F2, the hidden session
  locked. If stage 2 is unreliable on the hardware after a reasonable go,
  reverting it and keeping stage 1 is an acceptable outcome (Intent: (2) is
  welcome, not essential).

## Left to the builder

- Exact sway session `Name=`; the switch key; how to switch to VT 2's greeter
  without a password; whether noctalia locks on session deactivation.
- How to test each stage: config evaluation checks in `tests/zenbook-config.nix`,
  the existing NixOS VM test (`tests/vm.py`, `nixosConfigurations.vm`) for
  "greeter comes up and sway session is listed", and a hands-on checklist for
  Grant.
