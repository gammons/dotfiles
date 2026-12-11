{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.sway = {
    enable = true;
    package = pkgs.swayfx;
    # Sway tools are listed in modules/packages.nix.
    extraPackages = [ ];
  };
  security.pam.services.swaylock = { };

  programs.noctalia = {
    enable = true;
    systemd.enable = true;
  };
  systemd.user.services.noctalia = {
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig.RestartSec = 1;
  };

  services.displayManager.noctalia-greeter = {
    enable = true;
    settings = {
      session.default = "Sway";
      cursor.size = 32;
    };
    cursorTheme = {
      package = pkgs.comixcursors.White;
      name = "ComixCursors-White";
    };
  };
  services.greetd = {
    enable = true;
    # The greeter finds sessions in $XDG_DATA_DIRS/wayland-sessions; greetd starts
    # it with an empty environment, so point it at NixOS's session list. greetd
    # runs `exec <command>`, so a bare VAR=value prefix would be taken as the
    # program name; set it through env.
    settings.default_session = {
      command = "${lib.getExe' pkgs.coreutils "env"} XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share ${lib.getExe' config.services.displayManager.noctalia-greeter.package "noctalia-greeter-session"}";
      user = "greeter";
    };
  };

  xdg.portal = {
    enable = true;
    wlr.enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  };

  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;
    wireplumber.enable = true;
  };

  services.gnome.gnome-keyring.enable = true;
  services.upower.enable = true;
  security.polkit.enable = true;

  programs.steam.enable = true;
  programs.thunar.enable = true;
  services.tumbler.enable = true;
  services.gvfs.enable = true;
  programs.localsend = {
    enable = true;
    # nixpkgs' wrapper puts zlib on LD_LIBRARY_PATH with literal quotes, so
    # libz.so.1 isn't found. Re-wrap with a correct path; drop once fixed upstream.
    package = pkgs.symlinkJoin {
      name = "localsend-${pkgs.localsend.version}";
      paths = [ pkgs.localsend ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/localsend_app \
          --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ pkgs.zlib ]}
      '';
      inherit (pkgs.localsend) meta;
    };
  };
  programs.gpu-screen-recorder.enable = true;

  # Run prebuilt binaries (~/.local/bin, npm globals, mise-built runtimes).
  programs.nix-ld.enable = true;

  # Run AppImages directly (Grok Bot; see home/default.nix).
  programs.appimage = {
    enable = true;
    binfmt = true;
  };

  # sway/scripts/startup starts Arch's xfce-polkit, which doesn't exist here.
  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "polkit-gnome authentication agent";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
    };
  };

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    nerd-fonts.caskaydia-mono
    nerd-fonts.roboto-mono
  ];
}
