# Evaluation-time assertions on the Zenbook config; fails the build with the list of problems.
{ pkgs, config }:
let
  inherit (pkgs) lib;
  c = config;
  users = lib.attrNames c.my.users;
  login = c.services.logind.settings.Login;
  rootKeys = c.users.users.root.openssh.authorizedKeys;
  hm = u: c.home-manager.users.${u};
  vt2 = c.systemd.services.greetd-vt2 or { };
  vt2Toml =
    if vt2 ? serviceConfig.ExecStart then
      builtins.fromTOML (
        builtins.unsafeDiscardStringContext (
          builtins.readFile (lib.last (lib.splitString " " vt2.serviceConfig.ExecStart))
        )
      )
    else
      { };
  # Does this PAM service's auth stack use pam_fprintd, directly or through the
  # services it substacks/includes (greetd's auth is `substack login`)?
  fprint =
    svc:
    let
      lines = lib.splitString "\n" c.security.pam.services.${svc}.text;
      refs = lib.concatMap (
        l:
        let
          m = builtins.match "auth +(substack|include) +([^ ]+).*" l;
        in
        if m == null then [ ] else [ (lib.elemAt m 1) ]
      ) lines;
    in
    lib.any (l: builtins.match "auth .*pam_fprintd\\.so.*" l != null) lines || lib.any fprint refs;
  checks = [
    { ok = c.networking.hostName == "zenbook"; msg = "hostName is zenbook"; }
    { ok = c.boot.kernelPackages.kernel.version == pkgs.linuxPackages_latest.kernel.version; msg = "kernel is linuxPackages_latest"; }
    { ok = c.boot.loader.systemd-boot.enable; msg = "systemd-boot enabled"; }
    { ok = c.boot.initrd.luks.devices ? crypted; msg = "LUKS device crypted"; }
    { ok = c.fileSystems."/".fsType == "btrfs"; msg = "/ is btrfs"; }
    { ok = lib.any (s: s.device == "/.swapvol/swapfile") c.swapDevices; msg = "swap file configured"; }
    { ok = c.boot.resumeDevice == "/dev/mapper/crypted"; msg = "resume device"; }
    { ok = lib.any (p: builtins.match "resume_offset=[0-9]+" p != null) c.boot.kernelParams; msg = "resume_offset kernel parameter"; }
    { ok = c.zramSwap.enable; msg = "zram on"; }
    { ok = login.HandleLidSwitch == "suspend-then-hibernate"; msg = "lid suspend-then-hibernate"; }
    { ok = c.systemd.sleep.settings.Sleep.HibernateDelaySec == "2h"; msg = "HibernateDelaySec 2h"; }
    { ok = c.services.power-profiles-daemon.enable; msg = "power-profiles-daemon on"; }
    { ok = !c.services.tlp.enable; msg = "TLP off"; }
    { ok = c.hardware.cpu.amd.updateMicrocode; msg = "AMD microcode (nixos-hardware)"; }
    { ok = c.hardware.enableRedistributableFirmware; msg = "redistributable firmware"; }
    { ok = c.services.fwupd.enable; msg = "fwupd on"; }
    { ok = c.hardware.bluetooth.enable; msg = "bluetooth on"; }
    { ok = c.virtualisation.libvirtd.enable && c.programs.virt-manager.enable; msg = "libvirt + virt-manager"; }
    { ok = lib.all (u: lib.elem "libvirtd" c.users.users.${u}.extraGroups) users; msg = "users in libvirtd"; }
    { ok = lib.all (u: c.users.users.${u}.initialPassword == null && c.users.users.${u}.hashedPassword == null && c.users.users.${u}.initialHashedPassword == null) users; msg = "no passwords in the repo"; }
    { ok = c.services.openssh.enable && c.services.openssh.settings.PasswordAuthentication == false; msg = "sshd key-only"; }
    { ok = c.services.openssh.settings.PermitRootLogin == "prohibit-password"; msg = "root login by key only"; }
    { ok = rootKeys.keyFiles != [ ] || rootKeys.keys != [ ]; msg = "root has an SSH key"; }
    { ok = c.services.displayManager.noctalia-greeter.enable; msg = "Noctalia Greeter"; }
    {
      ok =
        let
          g = c.services.displayManager.noctalia-greeter;
          sway = builtins.readFile ../base/.config/sway/config;
        in
        lib.all (
          u:
          let
            pc = (hm u).home.pointerCursor;
          in
          pc.name == "ComixCursors-White"
          && pc.size == 32
          && g.cursorTheme.name == pc.name
          && g.settings.cursor.size == pc.size
          && lib.hasInfix "seat * xcursor_theme ${pc.name} ${toString pc.size}\n" sway
        ) users;
      msg = "cursor is ComixCursors-White 32 in apps, sway and the greeter";
    }
    { ok = c.services.displayManager.noctalia-greeter.settings.output.scales or "" == "eDP-1:1.5; DP-1:1; DP-2:1; DP-3:1; DP-4:1"; msg = "greeter scales match sway's outputs"; }
    { ok = lib.hasInfix (builtins.unsafeDiscardStringContext "XDG_DATA_DIRS=${c.services.displayManager.sessionData.desktops}/share") (builtins.unsafeDiscardStringContext c.services.greetd.settings.default_session.command); msg = "greeter sees NixOS sessions"; }
    { ok = vt2 != { } && lib.elem "graphical.target" vt2.wantedBy; msg = "greetd-vt2 enabled"; }
    { ok = lib.elem "getty@tty2.service" (vt2.conflicts or [ ]); msg = "greetd-vt2 conflicts with getty@tty2"; }
    { ok = !(c.systemd.services."autovt@tty2".enable or true); msg = "autovt@tty2 masked"; }
    { ok = (vt2Toml.terminal.vt or null) == 2 && (vt2Toml.terminal.switch or null) == false; msg = "greetd-vt2 on VT 2, doesn't take the screen at boot"; }
    { ok = (vt2Toml.default_session or null) == c.services.greetd.settings.default_session; msg = "greetd-vt2 runs the same greeter as VT 1"; }
    { ok = c.services.fprintd.enable; msg = "fprintd on (Elan 04f3:0c6e reader)"; }
    { ok = fprint "sudo" && fprint "polkit-1"; msg = "fingerprint for sudo and polkit"; }
    { ok = !fprint "greetd"; msg = "greeter keeps the password (it unlocks gnome-keyring)"; }
    { ok = !fprint "login"; msg = "no pam_fprintd in login (noctalia's lock screen drives the reader itself)"; }
    { ok = c.programs.appimage.enable && c.programs.appimage.binfmt; msg = "AppImage support with binfmt"; }
    { ok = lib.all (u: (hm u).systemd.user.services ? grok-bot-download) users; msg = "grok-bot-download service"; }
    { ok = lib.all (u: (hm u).systemd.user.services.grok-bot-download.Unit.ConditionPathExists or "" == "!%h/Applications/Grok_Bot.AppImage") users; msg = "grok-bot-download only when missing"; }
    { ok = lib.all (u: (hm u).xdg.desktopEntries ? grok-bot) users; msg = "Grok Bot menu entry"; }
    { ok = lib.all (u: lib.hasInfix "--no-sandbox" (hm u).xdg.desktopEntries.grok-bot.exec or "") users; msg = "Grok Bot runs with --no-sandbox (upstream webview crash)"; }
    { ok = lib.all (u: lib.elem "x-scheme-handler/sand" (if (hm u).xdg.desktopEntries.grok-bot.mimeType or null == null then [ ] else (hm u).xdg.desktopEntries.grok-bot.mimeType)) users; msg = "Grok Bot handles sand:// sign-in links"; }
  ];
  failed = lib.filter (x: !x.ok) checks;
in
if failed == [ ] then
  pkgs.runCommand "zenbook-config" { } "touch $out"
else
  throw "zenbook-config failed:\n${lib.concatMapStringsSep "\n" (x: "  - ${x.msg}") failed}"
