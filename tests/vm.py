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
