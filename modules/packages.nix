{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # CLI
    git
    gnumake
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

    # Found on the Arch laptop (2026-12-05 scan)
    kubectl
    terraform
    google-cloud-sdk
    dotnet-sdk
    postgresql
    mosh
    csvlens
    vhs
    wtype
    rsync
    zip
    nfs-utils

    opencode
    claude-code
    doppler
    render-cli
    agent-browser

    powertop
    ddcutil
    i2c-tools
    lshw
    dmidecode
    libinput

    kitty
    cameractrls
    orca-slicer
    paseo
    spotifast
    handy
  ];
}
