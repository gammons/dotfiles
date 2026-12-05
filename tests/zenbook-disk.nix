{ pkgs, disko }:
disko.lib.testLib.makeDiskoTest {
  inherit pkgs;
  name = "zenbook-disk";
  # Test disks are 4 GiB, so shrink the swap file.
  disko-config = import ../hosts/zenbook/disk.nix { swapSize = "512M"; };
  extraSystemConfig = ../hosts/zenbook/sleep.nix;
  enableOCR = true;
  bootCommands = ''
    machine.wait_for_text("[Pp]assphrase for")
    machine.send_chars("secretsecret\n")
  '';
  extraTestScript = ''
    machine.succeed("cryptsetup isLuks /dev/vda2")
    machine.succeed("test -e /dev/mapper/crypted")
    for mnt in ["/", "/home", "/nix"]:
        machine.succeed(f"findmnt -n -o FSTYPE {mnt} | grep -qx btrfs")
        machine.succeed(f"findmnt -n -o OPTIONS {mnt} | grep -q compress=zstd")
    machine.succeed("findmnt -n -o FSTYPE /boot | grep -qx vfat")
    swaps = machine.succeed("swapon --show=NAME --noheadings")
    assert "/.swapvol/swapfile" in swaps, swaps
    assert "zram" in swaps, swaps
    machine.succeed("grep -q 'resume=/dev/mapper/crypted' /proc/cmdline")
    machine.succeed("systemd-analyze cat-config systemd/logind.conf | grep -qx 'HandleLidSwitch=suspend-then-hibernate'")
    machine.succeed("systemd-analyze cat-config systemd/logind.conf | grep -qx 'HandleLidSwitchExternalPower=suspend-then-hibernate'")
    machine.succeed("systemd-analyze cat-config systemd/sleep.conf | grep -qx 'HibernateDelaySec=2h'")
  '';
}
