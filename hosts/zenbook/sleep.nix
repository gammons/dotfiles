{ ... }:
{
  # Compressed RAM swap is used first; the btrfs swap file holds hibernation images.
  zramSwap.enable = true;

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
  };
  systemd.sleep.settings.Sleep.HibernateDelaySec = "2h";

  # resume_offset for the swap file is added in hosts/zenbook/default.nix after install.
  boot.resumeDevice = "/dev/mapper/crypted";
}
