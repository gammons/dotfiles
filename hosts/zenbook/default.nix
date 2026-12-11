# ASUS Zenbook S 13 OLED (UM5302TA): Ryzen 7 6800U, Radeon 680M.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = with inputs.nixos-hardware.nixosModules; [
    (import ./disk.nix { })
    ./sleep.nix
    ./greeter-vt2.nix
    ./hardware-configuration.nix
    common-cpu-amd
    common-cpu-amd-pstate
    common-gpu-amd
    common-pc-laptop
    common-pc-ssd
  ];

  networking.hostName = "zenbook";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;
  # From: btrfs inspect-internal map-swapfile -r /.swapvol/swapfile (on the Zenbook).
  # Re-check it if the swap file is ever recreated.
  boot.kernelParams = [ "resume_offset=533760" ];

  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth.enable = true;
  services.fwupd.enable = true;
  # Elan 04f3:0c6e reader; enroll with fprintd-enroll. Fingerprint works for sudo
  # and polkit. login stays password-only: noctalia's lock screen checks passwords
  # against it while driving the reader itself, and greetd's auth substacks it, so
  # the greeter keeps the password that unlocks gnome-keyring.
  services.fprintd.enable = true;
  security.pam.services.login.fprintAuth = false;

  # Match the output scales in base/.config/sway/config; the greeter's automatic
  # scale is larger than sway's 1.5 on the laptop panel.
  services.displayManager.noctalia-greeter.settings.output.scales =
    "eDP-1:1.5; DP-1:1; DP-2:1; DP-3:1; DP-4:1";
  # noctalia's power widget uses this; common-pc-laptop turns TLP off when it's on.
  services.power-profiles-daemon.enable = true;

  services.openssh.settings = {
    PasswordAuthentication = false;
    PermitRootLogin = "prohibit-password";
  };

  virtualisation.libvirtd.enable = true;
  programs.virt-manager.enable = true;

  users.users = lib.mapAttrs (_: _: { extraGroups = [ "libvirtd" ]; }) config.my.users // {
    # No passwords in this public repo: root accepts this key, and user passwords
    # are set with passwd during install.
    root.openssh.authorizedKeys.keyFiles = [ ./root-authorized-keys ];
  };
}
