{ config, ... }:
{

  boot = {
    kernelParams = [ "amd_pstate=active" ];
    kernelModules = [
      "kvm-amd"
    ];
    initrd.availableKernelModules = [
      "nvme"
      "xhci_pci"
      "ahci"
      "usb_storage"
      "usbhid"
      "sd_mod"
    ];
  };

  services = {
    fstrim.enable = true;
    xserver.videoDrivers = [ "nvidia" ];
  };

  hardware = {
    enableRedistributableFirmware = true;

    bluetooth = {
      enable = true;
      powerOnBoot = true;
      settings.General.Experimental = true;
    };

    graphics.enable = true;
    nvidia = {
      open = true;
      package = config.boot.kernelPackages.nvidiaPackages.latest;
      nvidiaSettings = true;
      modesetting.enable = true;
    };

    cpu.amd.updateMicrocode = true;
  };

  fileSystems."/" = {
    device = "/dev/disk/by-uuid/b4fcbac0-9677-4eba-bdb3-e9886dea3988";
    fsType = "xfs";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/41F7-73F7";
    fsType = "vfat";
    options = [
      "fmask=0022"
      "dmask=0022"
    ];
  };

  # MSI M570 2 TB, its own drive for the ttt gate cache: small random I/O
  # off the root disk. The cache is rebuildable, so a missing drive must not
  # block boot (nofail); the bind then stays unmounted and ttt runs cold.
  fileSystems."/cache" = {
    device = "/dev/disk/by-uuid/eb1a3746-46cc-41ec-b1eb-e20bd6f0a84f";
    fsType = "xfs";
    options = [
      "noatime"
      "nofail"
    ];
  };

  fileSystems."/home/rmu/.cache/ttt-gate-cache" = {
    device = "/cache/ttt-gate-cache";
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.requires-mounts-for=/cache"
    ];
  };

  # The ttt working copies and ttt's other hot caches live on the same drive.
  # /t holds uncommitted work and is not rebuildable: the folder under the
  # bind is left empty, so a missing drive shows an empty /t, never a stale one.
  fileSystems."/t" = {
    device = "/cache/t";
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.requires-mounts-for=/cache"
    ];
  };

  fileSystems."/home/rmu/.cache/ttt" = {
    device = "/cache/home-cache/ttt";
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.requires-mounts-for=/cache"
    ];
  };

  fileSystems."/home/rmu/.cache/ttt-search" = {
    device = "/cache/home-cache/ttt-search";
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.requires-mounts-for=/cache"
    ];
  };

  fileSystems."/home/rmu/.cache/ttt-pool" = {
    device = "/cache/home-cache/ttt-pool";
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.requires-mounts-for=/cache"
    ];
  };

  # 64 GiB. Size is MiB. XFS root can't shrink, so this is a file.
  swapDevices = [
    {
      device = "/swapfile";
      size = 64 * 1024;
    }
  ];

  networking = {
    useDHCP = false;
    useNetworkd = true;
  };

  systemd.network = {
    enable = true;
    networks."1-UPLINK" = {
      matchConfig.Name = "eno1";
      networkConfig.DHCP = "yes";
    };
  };

  nixpkgs.hostPlatform = "x86_64-linux";
  nixpkgs.config.allowUnfree = true;
}
