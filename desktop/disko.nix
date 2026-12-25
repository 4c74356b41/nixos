{
  disko.devices = {
    disk = {
      # Use PCI /dev/disk/by-path/ instead of /dev/disk/by-id/ because both
      # Netac NVMe SSD 256GB drives report duplicate NVMe namespace IDs.
      # Attribute ordering matters: nvme0 is partitioned first so
      # /dev/disk/by-partlabel/disk-nvme0-btrfs exists when mkfs.btrfs runs on nvme1.
      nvme0 = {
        type = "disk";
        device = "/dev/disk/by-path/pci-0000:03:00.0-nvme-1";
        content = {
          type = "gpt";
          partitions = {
            btrfs = {
              size = "100%";
            };
          };
        };
      };

      nvme1 = {
        type = "disk";
        device = "/dev/disk/by-path/pci-0000:01:00.0-nvme-1";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "512M";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              size = "100%";
              content = {
                type = "btrfs";
                extraArgs = [
                  "-f"
                  "-L"
                  "nixos"
                  "--data"
                  "raid0"
                  "--metadata"
                  "raid1"
                  "/dev/disk/by-partlabel/disk-nvme0-btrfs"
                ];
                subvolumes = {
                  "@" = {
                    mountpoint = "/";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  "@home" = {
                    mountpoint = "/home";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  "@nix" = {
                    mountpoint = "/nix";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                };
              };
            };
          };
        };
      };
    };
  };
}
