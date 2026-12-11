{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Read only to list files; links point at the live repo in ~/dotfiles.
  base = ../base;

  excluded = [
    ".stow-local-ignore"
    # These run /usr/bin/noctalia; modules/desktop.nix provides the unit.
    ".config/systemd/user/noctalia.service"
    ".config/systemd/user/graphical-session.target.wants/noctalia.service"
    # Execs /usr/bin/slack; the nixpkgs desktop entry is used instead.
    ".local/share/applications/slack.desktop"
  ];

  listFiles =
    dir: prefix:
    lib.concatLists (
      lib.mapAttrsToList (
        name: type:
        let
          rel = if prefix == "" then name else "${prefix}/${name}";
        in
        if type == "directory" then listFiles (dir + "/${name}") rel else [ rel ]
      ) (builtins.readDir dir)
    );

  dotfiles = lib.subtractLists excluded (listFiles base "");
  repo = "${config.home.homeDirectory}/dotfiles/base";

  # Switch to "main" once the nixos branch is merged.
  cloneBranch = "nixos";
  cloneUrl = "https://github.com/gammons/dotfiles";
in
{
  home.file = lib.genAttrs dotfiles (path: {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/${path}";
  });

  # Sway's own cursor is set with `seat * xcursor_theme` in base/.config/sway/config.
  home.pointerCursor = {
    enable = true;
    package = pkgs.phinger-cursors;
    name = "phinger-cursors-dark";
    size = 24;
    gtk.enable = true;
  };
  gtk.enable = true;

  # changetheme owns this link; only create it on a fresh home.
  home.activation.themeCurrent = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    current="$HOME/.config/themes/current"
    if [ ! -e "$current" ] && [ ! -L "$current" ]; then
      run mkdir -p "$HOME/.config/themes"
      run ln -s kanagawa "$current"
    fi
  '';

  # On a fresh machine the links above point into a ~/dotfiles that doesn't exist
  # yet; clone it on first login. Retries until the network is up.
  systemd.user.services.dotfiles-clone = {
    Unit = {
      Description = "Clone ~/dotfiles on a fresh machine";
      ConditionPathExists = "!%h/dotfiles";
      ConditionPathIsSymbolicLink = "!%h/dotfiles";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${lib.getExe pkgs.git} clone --branch ${cloneBranch} ${cloneUrl} %h/dotfiles";
      Restart = "on-failure";
      RestartSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.stateVersion = "26.11";
}
