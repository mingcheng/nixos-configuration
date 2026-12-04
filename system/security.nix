# Workstation hardening. The firewall settings use lib.mkForce as a hard
# boundary: other modules cannot open ports, and TCP is only opened for SSH
# when it is enabled with openFirewall.
{ config, lib, ... }:
let
  ssh = config.services.openssh;
  coredumpsDisabled =
    !config.systemd.coredump.enable
    || (config.systemd.coredump.settings.Coredump.Storage or null) == "none";
in
{
  networking = {
    nftables.enable = lib.mkDefault true;
    firewall = {
      enable = true;
      allowedTCPPorts = lib.mkForce (lib.optionals (ssh.enable && ssh.openFirewall) ssh.ports);
      allowedUDPPorts = lib.mkForce [ ];
      allowedTCPPortRanges = lib.mkForce [ ];
      allowedUDPPortRanges = lib.mkForce [ ];
      trustedInterfaces = lib.mkForce [ "lo" ];
      allowPing = lib.mkDefault true;
      # Strict reverse-path filtering drops replies arriving on the mihomo TUN
      # device, whose routes live in a separate policy-routing table.
      checkReversePath = lib.mkDefault "loose";
    };
  };

  security.sudo.extraConfig = ''
    Defaults timestamp_timeout=5
    Defaults use_pty
  '';

  boot.kernel.sysctl = {
    "kernel.dmesg_restrict" = 1;
    # Unlike security.protectKernelImage, disabling kexec alone preserves hibernation.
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

  systemd = {
    coredump.settings.Coredump = {
      Storage = lib.mkDefault "none";
      ProcessSizeMax = lib.mkDefault 0;
    };

    # With coredump storage disabled, Plasma's DrKonqi pickup service spins
    # until its 30-minute timeout on every login and leaves a failed user unit.
    services."drkonqi-coredump-processor@".enable = lib.mkIf (
      config.services.desktopManager.plasma6.enable && coredumpsDisabled
    ) (lib.mkDefault false);

    user.units = lib.mkIf (config.services.desktopManager.plasma6.enable && coredumpsDisabled) {
      "drkonqi-coredump-pickup.service".enable = lib.mkDefault false;
      "drkonqi-coredump-launcher.socket".enable = lib.mkDefault false;
    };
  };

  # Published container ports bind to loopback unless a mapping names an
  # address, so `docker run -p` cannot bypass the host firewall.
  virtualisation.docker.daemon.settings = {
    ip = "127.0.0.1";
    default-network-opts.bridge = {
      "com.docker.network.bridge.host_binding_ipv4" = "127.0.0.1";
    };
  };
}
