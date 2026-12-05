# Disko layout for the Zenbook. A function so tests can shrink the swap file.
{
  swapSize ? "16G",
  ...
}:
let
  btrfsOpts = [
    "compress=zstd"
    "noatime"
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/nvme0n1";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "crypted";
            # Read only while formatting (nixos-anywhere --disk-encryption-keys);
            # at boot the passphrase is typed.
            passwordFile = "/tmp/secret.key";
            settings.allowDiscards = true;
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/root" = {
                  mountpoint = "/";
                  mountOptions = btrfsOpts;
                };
                "/home" = {
                  mountpoint = "/home";
                  mountOptions = btrfsOpts;
                };
                "/nix" = {
                  mountpoint = "/nix";
                  mountOptions = btrfsOpts;
                };
                "/swap" = {
                  mountpoint = "/.swapvol";
                  swap.swapfile.size = swapSize;
                };
              };
            };
          };
        };
      };
    };
  };
}
