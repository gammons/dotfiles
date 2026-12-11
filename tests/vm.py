import re

machine.wait_for_unit("multi-user.target")

with subtest("base: users, shells, nix settings, locale"):
    for user, uid in [("grant", 1000), ("grant-work", 1001)]:
        fields = machine.succeed(f"getent passwd {user}").strip().split(":")
        assert fields[2] == str(uid), f"{user} uid is {fields[2]}, expected {uid}"
        assert fields[6].endswith("/bin/zsh"), f"{user} shell is {fields[6]}"
        machine.succeed(f"id -nG {user} | grep -qw wheel")
    machine.succeed("grep -Eq '^experimental-features = .*flakes' /etc/nix/nix.conf")
    machine.succeed('[ "$(hostname)" = nixos-vm ]')
    machine.succeed("readlink /etc/localtime | grep -q America/New_York")

with subtest("services: system daemons and user groups"):
    for unit in [
        "NetworkManager.service",
        "systemd-resolved.service",
        "docker.service",
        "tailscaled.service",
        "avahi-daemon.service",
        "sshd.service",
        "cups.socket",
    ]:
        machine.wait_for_unit(unit)
    machine.succeed("grep -q '^wifi.backend=iwd' /etc/NetworkManager/NetworkManager.conf")
    machine.succeed("grep -q mdns4_minimal /etc/nsswitch.conf")
    for user in ["grant", "grant-work"]:
        machine.succeed(f"id -nG {user} | grep -qw docker")
        machine.succeed(f"id -nG {user} | grep -qw networkmanager")

with subtest("packages: every tool is on PATH"):
    binaries = [
        # CLI
        "git", "ghostty", "foot", "atuin", "bat", "btop", "eza", "fd", "fzf",
        "jq", "nvim", "starship", "ag", "tig", "tmux", "tree-sitter", "wget",
        "unzip", "htop", "nnn", "telnet", "dig", "keychain", "screenfetch",
        "restic", "brightnessctl", "impala", "fc-list",
        # Wayland tools
        "fuzzel", "grim", "slurp", "swappy", "satty", "wayfreeze", "swaybg",
        "swayidle", "swaylock", "swaync", "swayosd-server", "waybar", "wl-copy",
        "wlsunset", "playerctl", "pavucontrol",
        # Dev
        "docker-compose", "helm", "k9s", "aws", "bun", "gh", "go", "mise",
        "node", "pnpm",
        # Apps
        "google-chrome-stable", "slack", "spotify", "obsidian", "pcmanfm",
        "system-config-printer",
    ]
    missing = [b for b in binaries if machine.execute(f"command -v {b}")[0] != 0]
    assert not missing, f"missing from PATH: {missing}"
    machine.succeed("docker buildx version")
    machine.succeed("docker compose version")

with subtest("desktop: greetd, swayfx, noctalia unit, fonts, portals"):
    machine.wait_for_unit("greetd.service")
    greetd_toml = machine.succeed(
        "grep -o '/nix/store/[^ ]*-greetd.toml' /etc/systemd/system/greetd.service"
    ).strip()
    greetd_cfg = machine.succeed(f"cat {greetd_toml}")
    assert "noctalia-greeter-session" in greetd_cfg and "tuigreet" not in greetd_cfg, greetd_cfg
    data_dirs_match = re.search(r"XDG_DATA_DIRS=(\S+)", greetd_cfg)
    assert data_dirs_match, f"greeter command doesn't set XDG_DATA_DIRS: {greetd_cfg}"
    data_dirs = data_dirs_match.group(1)
    machine.succeed(f"env XDG_DATA_DIRS={data_dirs} noctalia-greeter sessions | grep -qx Sway")
    machine.succeed('[ "$(stat -c %U /var/lib/noctalia-greeter)" = greeter ]')
    toml = machine.succeed("cat /var/lib/noctalia-greeter/greeter.toml")
    assert 'default = "Sway"' in toml and "phinger-cursors-dark" in toml and "size = 24" in toml, toml
    # The greeter itself stays up: greetd restarts a greeter that exits immediately.
    machine.wait_until_succeeds("pgrep -u greeter -f noctalia-greeter-compositor")
    machine.sleep(5)
    machine.succeed("pgrep -u greeter -f noctalia-greeter-compositor")
    machine.succeed('[ "$(systemctl show greetd -p NRestarts --value)" = 0 ]')
    machine.succeed("nix-store -qR /run/current-system | grep -q -- '-swayfx-unwrapped-'")
    unit = machine.succeed("cat /etc/systemd/user/noctalia.service")
    assert "ExecStart=/nix/store/" in unit and "/bin/noctalia" in unit, unit
    assert "RestartSec=1" in unit, unit
    assert "StartLimitIntervalSec=0" in unit, unit
    machine.succeed("test -L /etc/systemd/user/graphical-session.target.wants/noctalia.service")
    machine.succeed("fc-list | grep -q 'CaskaydiaMono Nerd Font'")
    machine.succeed("fc-list | grep -q 'RobotoMono Nerd Font'")
    machine.succeed("fc-list | grep -q 'Noto Color Emoji'")
    machine.succeed("test -e /run/current-system/sw/share/xdg-desktop-portal/portals/wlr.portal")
    machine.succeed("test -e /run/current-system/sw/share/xdg-desktop-portal/portals/gtk.portal")
    machine.succeed("test -e /etc/pam.d/swaylock")


def hm_target(path):
    """Follow Home Manager's /nix/store link chain; return the first target outside the store."""
    target = path
    while True:
        target = machine.succeed(f"readlink '{target}'").strip()
        if not target.startswith("/nix/store/"):
            return target


def hm_unit(user):
    """Home Manager escapes the user name in its unit (grant-work -> grant\\x2dwork)."""
    escaped = machine.succeed(f"systemd-escape --path {user}").strip()
    return f"home-manager-{escaped}.service"


with subtest("home: per-file dotfile links for both users"):
    for user in ["grant", "grant-work"]:
        machine.wait_for_unit(hm_unit(user))
        home = f"/home/{user}"
        repo = f"{home}/dotfiles/base"
        for rel in [
            ".zshrc",
            ".config/sway/config",
            ".config/fuzzel/fuzzel.ini",
            ".config/themes/kanagawa/sway.conf",
            ".bin/changetheme",
        ]:
            got = hm_target(f"{home}/{rel}")
            assert got == f"{repo}/{rel}", f"{user}: {rel} -> {got}"
        # Directories are real, not folded links into the repo.
        machine.succeed(f"test -d {home}/.config/sway -a ! -L {home}/.config/sway")
        for rel in [
            ".config/systemd/user/noctalia.service",
            ".config/systemd/user/graphical-session.target.wants/noctalia.service",
            ".local/share/applications/slack.desktop",
            ".stow-local-ignore",
        ]:
            machine.fail(f"test -e {home}/{rel} -o -L {home}/{rel}")

with subtest("home: themes/current defaults to kanagawa and is never overwritten"):
    for user in ["grant", "grant-work"]:
        current = f"/home/{user}/.config/themes/current"
        assert machine.succeed(f"readlink {current}").strip() == "kanagawa"
        machine.succeed(f"ln -sfn nord {current}")
        machine.succeed(f"systemctl restart '{hm_unit(user)}'")
        assert machine.succeed(f"readlink {current}").strip() == "nord"

with subtest("packages: tools found on the Arch laptop"):
    binaries = [
        # CLI / dev
        "kubectl", "terraform", "gcloud", "dotnet", "psql", "mosh", "csvlens",
        "vhs", "wtype", "rsync", "zip", "showmount",
        # AI / CLI
        "opencode", "claude", "doppler", "render", "agent-browser",
        # Hardware / diagnostics
        "powertop", "ddcutil", "i2cdetect", "lshw", "dmidecode", "libinput",
        # Desktop
        "kitty", "cameractrls", "orca-slicer", "paseo", "spotifast", "handy",
        "steam", "thunar", "localsend_app", "gpu-screen-recorder",
    ]
    missing = [b for b in binaries if machine.execute(f"command -v {b}")[0] != 0]
    assert not missing, f"missing from PATH: {missing}"

with subtest("desktop: nix-ld, thumbnails, gvfs, polkit agent"):
    machine.succeed("test -e /lib64/ld-linux-x86-64.so.2")
    machine.succeed("nix-store -qR /run/current-system | grep -q -- '-tumbler-'")
    machine.succeed("nix-store -qR /run/current-system | grep -q -- '-gvfs-'")
    unit = machine.succeed("cat /etc/systemd/user/polkit-gnome-authentication-agent-1.service")
    assert "/libexec/polkit-gnome-authentication-agent-1" in unit, unit
    machine.succeed(
        "test -L /etc/systemd/user/graphical-session.target.wants/polkit-gnome-authentication-agent-1.service"
    )

with subtest("home: dotfiles-clone service, skipped where ~/dotfiles exists"):
    for user in ["grant", "grant-work"]:
        unit = machine.succeed(f"cat /home/{user}/.config/systemd/user/dotfiles-clone.service")
        assert "clone --branch nixos https://github.com/gammons/dotfiles %h/dotfiles" in unit, unit
        assert "ConditionPathExists=!%h/dotfiles" in unit, unit
        assert "ConditionPathIsSymbolicLink=!%h/dotfiles" in unit, unit
        assert "Restart=on-failure" in unit, unit
        machine.succeed(f"test -L /home/{user}/.config/systemd/user/default.target.wants/dotfiles-clone.service")
        # In the VM ~/dotfiles is a symlink to the shared folder, so the service must skip.
        machine.succeed(f"loginctl enable-linger {user}")
        uid = machine.succeed(f"id -u {user}").strip()
        machine.wait_for_unit(f"user@{uid}.service")
        machine.wait_until_succeeds(
            f"systemctl --machine={user}@.host --user show dotfiles-clone -p ConditionResult | grep -qx ConditionResult=no"
        )
