{ config, lib, inputs, ... }:
let
  # Read only to list files; links point at the live repo in ~/dotfiles.
  base = "${inputs.dotfiles}/base";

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
        if type == "directory" then listFiles "${dir}/${name}" rel else [ rel ]
      ) (builtins.readDir dir)
    );

  dotfiles = lib.subtractLists excluded (listFiles base "");
  repo = "${config.home.homeDirectory}/dotfiles/base";
in
{
  home.file = lib.genAttrs dotfiles (path: {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/${path}";
  });

  # changetheme owns this link; only create it on a fresh home.
  home.activation.themeCurrent = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    current="$HOME/.config/themes/current"
    if [ ! -e "$current" ] && [ ! -L "$current" ]; then
      run mkdir -p "$HOME/.config/themes"
      run ln -s kanagawa "$current"
    fi
  '';

  home.stateVersion = "26.11";
}
