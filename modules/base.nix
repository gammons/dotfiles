{ config, lib, pkgs, ... }:
{
  options.my.users = lib.mkOption {
    type = lib.types.attrsOf lib.types.int;
    default = {
      grant = 1000;
      grant-work = 1001;
    };
    description = "Login users (name -> uid). Every user gets the same setup.";
  };

  config = {
    nix.settings.experimental-features = [ "nix-command" "flakes" ];
    nixpkgs.config.allowUnfree = true;

    time.timeZone = "America/New_York";
    i18n.defaultLocale = "en_US.UTF-8";
    console.keyMap = "us";

    programs.zsh.enable = true;

    users.users = lib.mapAttrs (_: uid: {
      isNormalUser = true;
      inherit uid;
      extraGroups = [ "wheel" ];
      shell = pkgs.zsh;
    }) config.my.users;

    system.stateVersion = "26.11";
  };
}
