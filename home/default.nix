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
    package = pkgs.comixcursors.White;
    name = "ComixCursors-White";
    size = 32;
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

  # Grok Bot updates its own AppImage and refuses to run once it's 14 days out of
  # date, so Nix only fetches the first copy; this URL redirects to the latest.
  systemd.user.services.grok-bot-download = {
    Unit = {
      Description = "Download the Grok Bot AppImage";
      ConditionPathExists = "!%h/Applications/Grok_Bot.AppImage";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "grok-bot-download" ''
        set -euo pipefail
        dest="$HOME/Applications/Grok_Bot.AppImage"
        mkdir -p "$HOME/Applications"
        ${lib.getExe pkgs.curl} -fL --retry 3 -o "$dest.part" \
          https://api2.cursor.sh/updates/download/stable/linux-x64/grok-bot-6f47c900083d6a0c
        chmod +x "$dest.part"
        mv "$dest.part" "$dest"
      '';
      Restart = "on-failure";
      RestartSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # --no-sandbox: upstream's Electron build crashes its sandboxed webview (the
  # agent's screen); see github.com/jordangarrison/grok-bot-flake. Browser sign-in
  # returns through sand:// links, so this entry has to handle them.
  xdg.desktopEntries.grok-bot = {
    name = "Grok Bot";
    exec = "${config.home.homeDirectory}/Applications/Grok_Bot.AppImage --no-sandbox %U";
    terminal = false;
    categories = [ "Utility" ];
    mimeType = [
      "x-scheme-handler/sand"
      "x-scheme-handler/grokbot"
    ];
  };

  home.stateVersion = "26.11";
}
