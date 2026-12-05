{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # CLI
    git
    ghostty
    foot
    atuin
    bat
    btop
    eza
    fd
    fzf
    jq
    neovim
    starship
    silver-searcher-ng
    tig
    tmux
    tree-sitter
    wget
    unzip
    htop
    nnn
    inetutils
    dnsutils
    keychain
    screenfetch
    restic
    brightnessctl
    impala
    fontconfig

    # Wayland tools
    fuzzel
    grim
    slurp
    swappy
    satty
    wayfreeze
    swaybg
    swayidle
    swaylock-effects
    swaynotificationcenter
    swayosd
    waybar
    wl-clipboard
    wlsunset
    playerctl
    pavucontrol

    # Dev
    docker-compose
    kubernetes-helm
    k9s
    awscli2
    bun
    gh
    go
    mise
    nodejs
    pnpm

    # Apps
    google-chrome
    slack
    spotify
    obsidian
    pcmanfm
    system-config-printer
  ];
}
