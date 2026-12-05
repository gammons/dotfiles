{ ... }:
{
  networking.hostName = "nixos-vm";

  # build-vm and the NixOS test replace these; they only let the toplevel evaluate.
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };
  boot.loader.grub.device = "nodev";

  users.users.grant.initialPassword = "changeme";
  users.users.grant-work.initialPassword = "changeme";
}
