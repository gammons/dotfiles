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
    machine.succeed(f"grep -q 'tuigreet --time --remember --cmd sway' {greetd_toml}")
    machine.succeed("[ \"$(stat -c %U /var/cache/tuigreet)\" = greeter ]")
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
