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
