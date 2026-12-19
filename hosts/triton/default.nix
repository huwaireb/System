{
  self,
  inputs,
  lib,
  pkgs,
  config,
  options,
  ...
}:
{
  imports = [
    inputs.rex.nixosModules.default
    inputs.fast-nix-gc.nixosModules.default
    ./hardware.nix
    ../../modules/nixos/wayland
  ];

  boot.kernelPackages = pkgs.linuxKernel.packages.linux_zen;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  # BFQ instead of kyber on NVMe: kyber ignores cgroup io weights, so the
  # t3code.service IOWeight=1000 did nothing and on-disk test Postgres
  # writeback starved the t3 server's SQLite fsyncs (multi-second stalls,
  # client reconnect loops).
  # slice_idle=0: BFQ's default 8 ms idle between a queue's sync reads let
  # ~80 parallel agent/gate readers drive the 990 PRO to 100% busy at
  # ~350 MB/s with 6 ms read await and every t land gate timing out.
  # Weights still apply without idling.
  # The M570 at /cache (gate cache, /t, ttt caches) holds no t3 state, so it
  # takes no scheduler: BFQ capped it at about 0.9 GB/s sequential and 60k
  # IOPS random writes under gate load against a ~10 GB/s rated drive. It is
  # matched by model, which survives NVMe renumbering; the second rule wins.
  services.udev.extraRules = ''
    ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTR{queue/scheduler}="bfq", ATTR{queue/iosched/slice_idle}="0"
    ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTRS{model}=="MSI M570*", ATTR{queue/scheduler}="none"
  '';

  # XFS metadata buffers (xfs_buf) hoard memory under the t build cache's
  # millions of files and reflinks: 3.29M of them held ~28 GB on 2026-11-16,
  # their pages in no meminfo field (not even MemAvailable), and the kernel
  # left them while gates stalled on memory (PSI full 22%) and swapped 12 GB
  # to zram. drop_caches 2 freed them in 6 s (MemAvailable 2 -> 30 GB).
  # Inode reclaim releases the inode cluster buffers, so reclaim inodes
  # harder; the timer drops reclaimable caches once the buffers pass 500k
  # (~4 GB at the measured ~8.5 KB each); 1M let the pool hit its memory
  # floor under 40+ queued lands. They regrow about 40k a minute
  # under gate load, so expect a drop every 10 minutes or so.
  boot.kernel.sysctl."vm.vfs_cache_pressure" = 300;

  # The ttt pool ships actions to PERU and mocha over a ~340 Mbit/s home
  # upload at 24-52 ms RTT; cubic held one tunnel's cwnd at 2-10 segments
  # after loss (782 MB retransmitted, 2026-11-17). BBR paces by measured
  # bandwidth and RTT instead of loss; it wants the fq qdisc.
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl."net.core.default_qdisc" = "fq";
  boot.kernel.sysctl."net.ipv4.tcp_congestion_control" = "bbr";
  systemd.services.xfs-buf-shrink = {
    description = "Drop reclaimable caches when XFS metadata buffers hoard memory";
    serviceConfig = {
      Type = "oneshot";
      Nice = 19;
    };
    script = ''
      n=$(${pkgs.gawk}/bin/awk '$1 == "xfs_buf" { print $3 }' /proc/slabinfo)
      if [ "''${n:-0}" -gt 500000 ]; then
        echo "xfs_buf $n > 500000: dropping reclaimable caches"
        echo 2 > /proc/sys/vm/drop_caches
      fi
    '';
  };
  systemd.timers.xfs-buf-shrink = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "10min";
      OnUnitActiveSec = "5min";
    };
  };

  # fast-nix-gc replaces nix.gc / nix.optimise here: liveness from the db
  # alone, so a sweep takes seconds rather than stalling builds for hours.
  nix.gc.automatic = lib.mkForce false;
  nix.optimise.automatic = lib.mkForce false;
  services.fast-nix-gc = {
    enable = true;
    automatic = true;
    dates = "hourly";
    deleteOlderThan = "14d";
    ensureFree = "250G";
    keepRecent = "3d";
  };
  services.fast-nix-optimise = {
    enable = true;
    automatic = true;
    dates = "daily";
  };

  networking.hostName = "triton";
  systemd.user.settings.Manager.DefaultLimitMEMLOCK = "infinity";
  security.pam.loginLimits = [
    {
      domain = "rmu";
      type = "-";
      item = "memlock";
      value = "unlimited";
    }
  ];

  # This machine serves the authentication hub even without an active session.
  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };
  networking.wireguard.interfaces.wg0 = {
    ips = [ "10.10.10.7/24" ];
    listenPort = 51820;
    privateKeyFile = "/var/secrets/wg0";

    peers = [
      {
        publicKey = "4hXlp6yqQNbmnb/ROQko5lGG6zUS9qpRio3l1tCO5yQ=";
        allowedIPs = [
          "10.10.10.0/24"
          "10.10.10.3/32"
        ];
        endpoint = "vpn.trio.ae:51820";
        persistentKeepalive = 25;
      }
    ];
  };

  # Direct to the Al Wasl office LAN (mocha, PERU, UNAS) through the office
  # UDM Pro Max's "triton-direct" WireGuard server, not the OCI hub.
  networking.wireguard.interfaces.wg-office = {
    ips = [ "10.68.0.2/32" ];
    privateKeyFile = "/var/secrets/wg-office";

    peers = [
      {
        publicKey = "UapuYzSE3gLUvMszQdWwfhCZ/lDu21dP8OPh1XhRxBk=";
        allowedIPs = [
          "192.168.0.0/24"
          "10.68.0.1/32"
        ];
        endpoint = "5.195.224.181:51821";
        persistentKeepalive = 25;
      }
    ];
  };

  home-manager.users.rmu = import ./home.nix;
  users.users.rmu = {
    isNormalUser = true;
    # t3code.service (from `t3 service install`) runs in the user manager;
    # keep it up without a login session.
    linger = true;
    initialPassword = "makebarty";
    extraGroups = [
      "wheel"
      "kvm"
      "libvirtd"
      "rex"
    ];
    shell = pkgs.fish;
    openssh.authorizedKeys.keys = [
      "sk-ecdsa-sha2-nistp256@openssh.com AAAAInNrLWVjZHNhLXNoYTItbmlzdHAyNTZAb3BlbnNzaC5jb20AAAAIbmlzdHAyNTYAAABBBMRKAc1asly75a8w7LNkOBFYdskjWOgLAJ09lc7W7tVZbvsNOcDh+3FB8MG+Zkl6jrYbQ541SsfOiRZ6FCUIV2MAAAALaWRAYmxpbmsuc2g= user@ipad"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFM0CwQ/afmHExkS2LtUEuJ1q/Uz9PKBbo1fVd2wiEI1 pub@rmu.ae"
    ];
  };

  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  # Smart cards (YubiKey, Nitrokey) for t's offline root ceremony
  # (lib/card talks to /run/pcscd/pcscd.comm). pcsc-lite asks polkit, which
  # refuses sessions that are not local and active, such as SSH; rmu is
  # allowed from any session.
  services.pcscd.enable = true;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if ((action.id == "org.debian.pcsc-lite.access_pcsc" ||
           action.id == "org.debian.pcsc-lite.access_card") &&
          subject.user == "rmu") {
        return polkit.Result.YES;
      }
    });
  '';

  services.openssh.enable = true;
  services.rex.loginServer = {
    enable = true;
    accounts.rmu.principals = [ "tailscale:huwaireb@github" ];
    tailscaleServe.enable = true;
  };
  programs.mosh.enable = true;
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "server";
  };

  # rex publishes a unix socket over tailscale, which makes tailscaled require
  # a root caller (or an operator that can `sudo tailscale`) for *any* serve
  # config update. Own the cliproxy route here as root instead of from its
  # unprivileged user unit.
  systemd.services.cliproxy-tailscale-serve = {
    description = "Expose cliproxyapi on the tailnet";
    after = [ "tailscaled.service" "rex-tailscale-serve.service" ];
    requires = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 5;
      ExecStartPre = "${pkgs.tailscale}/bin/tailscale wait";
      ExecStart = "${pkgs.tailscale}/bin/tailscale serve --bg --yes --https=8317 http://127.0.0.1:8317";
      ExecStop = "${pkgs.tailscale}/bin/tailscale serve --https=8317 off";
    };
  };

  programs.steam.enable = true;

  virtualisation.libvirtd.enable = true;
  environment.systemPackages = with pkgs; [
    tailscale
    virt-manager
    qemu
    chromium
  ];

  services.sunshine = {
    enable = true;
    autoStart = false;
    capSysAdmin = true;
    openFirewall = true;
    settings.origin_web_ui_allowed = "wan";
  };

  networking.firewall = {
    enable = true;

    allowedTCPPorts = [
      22
      80
      443
      631
    ];

    allowedUDPPorts = [
      631
      config.services.tailscale.port
      5353
      51820
    ];
  };

  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  programs.nix-ld.enable = true;
  # T3 Code's preview browser is a downloaded Chrome build; nix-ld must supply
  # its shared libraries. Assigning the list replaces the module default, so
  # extend that default rather than dropping zlib/openssl/curl/etc.
  programs.nix-ld.libraries =
    options.programs.nix-ld.libraries.default
    ++ (with pkgs; [
      glib
      nspr
      nss
      at-spi2-core # atk, atk-bridge, atspi
      dbus
      expat
      libgbm
      libxkbcommon
      systemd
      alsa-lib
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      # Not in T3's first error but loaded right after by headless Chrome.
      pango
      cairo
      cups
      libdrm
    ]);

  systemd.tmpfiles.rules = [ "d /t 0755 rmu users -" ];

  system.stateVersion = "25.05";
}
