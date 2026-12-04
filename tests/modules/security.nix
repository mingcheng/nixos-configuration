let
  t = import ../lib.nix;
  inherit (t) lib;
  config = t.eval [ ../../system/security.nix ];
  ssh = t.eval [
    ../../system/security.nix
    ../../services/sshd.nix
  ];
  changed = t.eval [
    ../../system/security.nix
    ../../services/sshd.nix
    {
      services.openssh.ports = [ 2222 ];
      networking.firewall = {
        allowedTCPPorts = [ 8080 ];
        allowPing = false;
        checkReversePath = "strict";
      };
    }
  ];
  private = t.eval [
    ../../system/security.nix
    ../../services/sshd.nix
    { services.openssh.openFirewall = false; }
  ];
  disabled = t.eval [
    ../../system/security.nix
    ../../services/sshd.nix
    { services.openssh.enable = false; }
  ];
  plasma = t.eval [
    ../../system/security.nix
    { services.desktopManager.plasma6.enable = true; }
  ];
  plasmaCoredumpsEnabled = t.eval [
    ../../system/security.nix
    {
      services.desktopManager.plasma6.enable = true;
      systemd.coredump.settings.Coredump = {
        Storage = "external";
        ProcessSizeMax = "2G";
      };
    }
  ];
  sysctls = {
    "kernel.dmesg_restrict" = 1;
    "kernel.kexec_load_disabled" = 1;
    "kernel.kptr_restrict" = 2;
    "kernel.randomize_va_space" = 2;
    "kernel.yama.ptrace_scope" = 1;
    "kernel.unprivileged_bpf_disabled" = 2;
    "net.core.bpf_jit_harden" = 2;
    "fs.protected_fifos" = 2;
    "fs.protected_hardlinks" = 1;
    "fs.protected_regular" = 2;
    "fs.protected_symlinks" = 1;
    "fs.suid_dumpable" = 0;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.secure_redirects" = 0;
    "net.ipv4.conf.default.secure_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.default.accept_source_route" = 0;
    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
    "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
    "net.ipv6.conf.all.accept_source_route" = 0;
    "net.ipv6.conf.default.accept_source_route" = 0;
    "net.ipv4.tcp_rfc1337" = 1;
    "net.ipv4.tcp_syncookies" = 1;
  };
in
t.check "modules/security" {
  evaluates = t.validSystem config;
  ssh-evaluates = t.validSystem ssh;
  overrides-evaluate = t.validSystem changed && t.validSystem private && t.validSystem disabled;
  plasma-evaluates = t.validSystem plasma && t.validSystem plasmaCoredumpsEnabled;
  firewall-lockdown =
    config.networking.nftables.enable
    && config.networking.firewall.enable
    && config.networking.firewall.allowedTCPPorts == [ ]
    && config.networking.firewall.allowedUDPPorts == [ ]
    && config.networking.firewall.allowedTCPPortRanges == [ ]
    && config.networking.firewall.allowedUDPPortRanges == [ ]
    && config.networking.firewall.trustedInterfaces == [ "lo" ]
    && config.networking.firewall.allowPing
    && config.networking.firewall.checkReversePath == "loose";
  sudo-hardening =
    lib.hasInfix "Defaults timestamp_timeout=5" config.security.sudo.extraConfig
    && lib.hasInfix "Defaults use_pty" config.security.sudo.extraConfig;
  kernel-hardening = lib.all (name: config.boot.kernel.sysctl.${name} == sysctls.${name}) (
    builtins.attrNames sysctls
  );
  hibernation-preserved =
    !config.security.protectKernelImage && !(builtins.elem "nohibernate" config.boot.kernelParams);
  namespaces-preserved = config.security.allowUserNamespaces && config.nix.settings.sandbox;
  coredump-disabled =
    config.systemd.coredump.settings.Coredump.Storage == "none"
    && config.systemd.coredump.settings.Coredump.ProcessSizeMax == 0
    && !(config.systemd.user.units ? "drkonqi-coredump-pickup.service")
    && !plasma.systemd.units."drkonqi-coredump-processor@.service".enable
    && !plasma.systemd.user.units."drkonqi-coredump-pickup.service".enable
    && !plasma.systemd.user.units."drkonqi-coredump-launcher.socket".enable
    && plasmaCoredumpsEnabled.systemd.units."drkonqi-coredump-processor@.service".enable
    && !(plasmaCoredumpsEnabled.systemd.user.units ? "drkonqi-coredump-pickup.service");
  docker-loopback =
    config.virtualisation.docker.daemon.settings.ip == "127.0.0.1"
    &&
      config.virtualisation.docker.daemon.settings.default-network-opts.bridge."com.docker.network.bridge.host_binding_ipv4"
      == "127.0.0.1";
  no-implicit-services =
    !config.services.openssh.enable
    && !config.virtualisation.docker.enable
    && !(config.systemd.services ? docker)
    && !(config.systemd.services ? sshd);
  ssh-service-ports =
    ssh.services.openssh.openFirewall
    && ssh.networking.firewall.allowedTCPPorts == [ 22 ]
    && ssh.networking.firewall.allowedUDPPorts == [ ];
  ssh-port-override =
    changed.networking.firewall.allowedTCPPorts == [ 2222 ]
    && !changed.networking.firewall.allowPing
    && changed.networking.firewall.checkReversePath == "strict";
  private-ssh-no-open-ports =
    private.services.openssh.enable && private.networking.firewall.allowedTCPPorts == [ ];
  disabled-ssh-no-open-ports =
    !disabled.services.openssh.enable
    && !(disabled.systemd.services ? sshd)
    && disabled.networking.firewall.allowedTCPPorts == [ ];
}
