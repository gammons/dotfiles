machine.wait_for_unit("greetd.service")
machine.wait_for_unit("greetd-vt2.service")


def greeter_ttys():
    """TTYs that have a logind greeter session."""
    out = machine.succeed(
        "loginctl list-sessions --json=short | jq -r '.[] | select(.class == \"greeter\") | .tty'"
    )
    return sorted(out.split())


with subtest("VT 2 waits: only VT 1's greeter at boot, VT 1 stays on screen"):
    machine.wait_until_succeeds("pgrep -u greeter -f noctalia-greeter-compositor")
    # Switching VTs while a greeter is still starting crashes its compositor
    # (noctalia-greeter 1.7.1; greetd restarts it). Wait until VT 1's is drawn.
    machine.wait_until_succeeds("journalctl -b -t noctalia-greeter | grep -q 'greeter initialized'", timeout=120)
    machine.sleep(3)
    assert greeter_ttys() == ["tty1"], greeter_ttys()
    assert machine.succeed("cat /sys/class/tty/tty0/active").strip() == "tty1"

with subtest("switching to VT 2 starts a second greeter there"):
    machine.succeed("chvt 2")
    machine.wait_until_succeeds(
        "loginctl list-sessions --json=short | jq -e 'any(.[]; .class == \"greeter\" and .tty == \"tty2\")'"
    )
    machine.fail("systemctl is-active getty@tty2.service autovt@tty2.service")
    machine.sleep(5)
    assert greeter_ttys() == ["tty1", "tty2"], greeter_ttys()
    for unit in ["greetd", "greetd-vt2"]:
        machine.succeed(f'[ "$(systemctl show {unit} -p NRestarts --value)" = 0 ]')
