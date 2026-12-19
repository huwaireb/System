{ lib, pkgs, ... }:
{
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

  boot.kernel.sysctl = {
    # Reboot ten seconds after a kernel panic.
    "kernel.panic" = 10;
    # An oops kills the faulting task but leaves the locks it held (e.g. mm
    # locks mid-munmap), wedging the box without ever panicking. Escalate
    # oopses and soft lockups so "kernel.panic" can reboot.
    "kernel.panic_on_oops" = 1;
    "kernel.softlockup_panic" = 1;
    "kernel.sysrq" = 0;
    "kernel.kptr_restrict" = 2;
    "net.core.bpf_jit_enable" = false;
    "kernel.ftrace_enabled" = false;
    "kernel.dmesg_restrict" = 1;
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;
    "fs.suid_dumpable" = 0;
    "kernel.perf_event_paranoid" = 3;
    "kernel.unprivileged_bpf_disabled" = 1;
  };

  # Arm the hardware watchdog so a hang that never reaches a panic (PID 1
  # stuck) still resets the machine.
  systemd.settings.Manager.RuntimeWatchdogSec = "30s";

  boot.kernelParams = [
    "panic=10"
    "randomize_kstack_offset=on"
    "vsyscall=none"
    "slab_nomerge"
    # No module.sig_enforce=1 or lockdown=integrity: nixpkgs signs each module
    # with its own key and only linuxPackages.rebuildImage embeds those certs
    # (modules.cer) in the kernel. The stock bzImage has an empty built-in
    # keyring, so enforcement rejects every module and the box can't boot.
    "page_poison=1"
    "page_alloc.shuffle=1"
    "sysrq_always_enabled=0"
    "rootflags=noatime"
    "lsm=landlock,apparmor,integrity"
    "fbcon=nodefer"
  ];

  boot.blacklistedKernelModules = [
    # Legacy protocols and filesystems only
    "af_802154"
    "appletalk"
    "atm"
    "ax25"
    "can"
    "dccp"
    "decnet"
    "econet"
    "ipx"
    "n-hdlc"
    "netrom"
    "p8022"
    "p8023"
    "psnap"
    "rds"
    "rose"
    "tipc"
    "x25"
    "adfs"
    "affs"
    "befs"
    "bfs"
    "cramfs"
    "efs"
    "exofs"
    "freevxfs"
    "gfs2"
    "hpfs"
    "jffs2"
    "minix"
    "nilfs2"
    "omfs"
    "qnx4"
    "qnx6"
    "sysv"
    "udf"
    "vivid"
    "firewire-core"
    "nouveu"
  ];
}
