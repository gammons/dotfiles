{ config, lib, ... }:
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

  # In the VM every user's ~/dotfiles is the host's repo, shared at /mnt/dotfiles.
  home-manager.users = lib.mapAttrs (_: _: hm: {
    home.file.dotfiles.source = hm.config.lib.file.mkOutOfStoreSymlink "/mnt/dotfiles";
  }) config.my.users;

  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = 8192;
      cores = 8;
      diskSize = 32768;
      qemu.options = [
        "-device virtio-vga-gl"
        "-display gtk,gl=on,show-cursor=on"
      ];
      forwardPorts = [
        {
          from = "host";
          host.port = 2222;
          guest.port = 22;
        }
      ];
      # Shares the dotfiles of whoever launches the VM; set DOTFILES_DIR to override.
      sharedDirectories.dotfiles = {
        source = ''"''${DOTFILES_DIR:-$HOME/dotfiles}"'';
        target = "/mnt/dotfiles";
        writable = true;
      };
    };
    services.openssh.settings.PasswordAuthentication = true;
    # QEMU's gtk,gl=on display draws virtio-gpu's hardware cursor upside down;
    # have sway draw the cursor into the frame instead.
    environment.sessionVariables.WLR_NO_HARDWARE_CURSORS = "1";
  };
}
