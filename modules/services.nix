{ config, lib, ... }:
{
  networking.networkmanager = {
    enable = true;
    wifi.backend = "iwd";
  };
  services.resolved.enable = true;

  virtualisation.docker.enable = true;
  services.tailscale.enable = true;

  services.printing.enable = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
  };

  services.openssh.enable = true;

  users.users = lib.mapAttrs (_: _: {
    extraGroups = [ "docker" "networkmanager" ];
  }) config.my.users;
}
