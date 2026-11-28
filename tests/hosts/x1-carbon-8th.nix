let
  t = import ../lib.nix;
  inherit (t) lib;
  config = t.eval [ ../../main.nix ];
  changed = t.eval [
    ../../main.nix
    {
      networking.hostName = "custom-x1";
      networking.proxy = {
        default = "http://proxy.example.test:3128";
        noProxy = "localhost,.example.test";
      };
      nix.settings = {
        max-jobs = 3;
        cores = 2;
      };
    }
  ];
  disabled = t.eval [
    ../../main.nix
    {
      networking.proxy = {
        default = null;
        noProxy = "";
      };
    }
  ];
  protocolProxy = t.eval [
    ../../main.nix
    {
      networking.proxy = {
        default = null;
        httpProxy = "http://http.example.test:3128";
        httpsProxy = "http://https.example.test:3129";
      };
    }
  ];
  proxyMatches =
    cfg:
    let
      expected = cfg.networking.proxy.envVars;
      names = builtins.attrNames expected;
    in
    lib.getAttrs names cfg.environment.sessionVariables == expected
    && lib.getAttrs names cfg.systemd.services.nix-daemon.environment == expected;
in
t.check "hosts/x1-carbon-8th" {
  evaluates = t.validSystem config;
  selection =
    config.networking.hostName == "x1-carbon-8th"
    && config.environment.variables.NIX_BUILD_HOST == "x1-carbon-8th";
  host-name-override =
    changed.networking.hostName == "custom-x1"
    && changed.environment.variables.NIX_BUILD_HOST == "x1-carbon-8th";
  shared-profile = config.nix.gc.automatic && config.time.timeZone == "Asia/Shanghai";
  online_hosts = lib.all (
    url: builtins.elem (toString (builtins.fetchurl url)) (map toString config.networking.hostFiles)
  ) (import ../../sources.nix).hosts;
  selected-user = config.workstation.users == [ "mingcheng" ];
  fingerprint-reader-disabled = lib.hasInfix ''ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="06cb", ATTR{idProduct}=="00bd", ATTR{authorized}="0"'' config.services.udev.extraRules;
  fingerprint-auth-disabled =
    !config.services.fprintd.enable
    && lib.all (pam: !(lib.hasInfix "pam_fprintd.so" pam.text)) (
      builtins.attrValues config.security.pam.services
    );
  wayland-desktop =
    !config.services.xserver.enable
    && config.programs.xwayland.enable
    && config.services.dbus.implementation == "broker"
    && config.services.desktopManager.plasma6.enable
    && config.services.displayManager.sddm.wayland.enable
    && config.services.displayManager.sddm.wayland.compositor == "kwin"
    && config.services.displayManager.defaultSession == "plasma";
  plasma-portals =
    config.xdg.portal.xdgOpenUsePortal
    && !(config.xdg.portal.config.common ? default)
    && config.xdg.portal.configPackages != [ ]
    && t.hasPackages config.xdg.portal.extraPortals [
      "xdg-desktop-portal-kde"
      "xdg-desktop-portal-gtk"
    ];
  user-applications = t.hasPackages config.users.users.mingcheng.packages [
    "vscode"

    "konsole"
    "dolphin"
    "fastfetch"
    "htop"
    "btop"
    "gnumake"

    "cmake"
    "ninja"
    "mise"
    "nixfmt"
    "gnupg"
    "stow"
    "zoxide"
    "jq"
    "aria2"
    "powershell"
    "opencode"
    "go"
    "gopls"
    "delve"
    "golangci-lint"
    "gotools"
    "rustup"
    "clang-wrapper"
    "lldb"
    "cargo"
  ];
  all-shared-applications-assigned = lib.all (
    package:
    builtins.elem package.outPath (
      map (installed: installed.outPath) config.users.users.mingcheng.packages
    )
  ) config.workstation.userPackages;
  cursor-remains-disabled = !(t.hasPackages config.users.users.mingcheng.packages [ "cursor" ]);
  applications-not-global =
    !(t.hasPackages config.environment.systemPackages [ "vscode" ])
    && !(t.hasPackages config.environment.systemPackages [ "cursor" ])
    && !(t.hasPackages config.environment.systemPackages [ "fastfetch" ])
    && !(t.hasPackages config.environment.systemPackages [ "konsole" ]);
  lts-kernel = lib.versions.majorMinor config.boot.kernelPackages.kernel.version == "6.12";
  early-graphics = builtins.elem "i915" config.boot.initrd.kernelModules;
  filesystem-loading =
    builtins.elem "f2fs" config.boot.initrd.kernelModules
    && !(builtins.elem "f2fs" config.boot.kernelModules);
  no-unused-kernel-parameters =
    !(lib.any (
      param: lib.hasPrefix "selinux=" param || lib.hasPrefix "fsck." param
    ) config.boot.kernelParams);
  # NetworkManager re-enables IPv6 on managed links, so no half-disabled sysctls.
  ipv6-left-to-networkmanager =
    config.networking.enableIPv6
    && !config.boot.kernel.sysctl."net.ipv6.conf.all.disable_ipv6"
    && !config.boot.kernel.sysctl."net.ipv6.conf.default.disable_ipv6";
  cargo-mirror-link =
    config.systemd.user.tmpfiles.users.mingcheng.rules == [
      "L %h/.cargo/config.toml - - - - /etc/cargo/mainland.toml"
    ];
  systemd-boot =
    config.boot.loader.systemd-boot.enable
    && !config.boot.loader.grub.enable
    && config.boot.loader.efi.efiSysMountPoint == "/boot";
  disk-resume = config.boot.resumeDevice == "/dev/disk/by-label/test-swap";
  usb2-port-isolation =
    let
      path = config.systemd.paths.x1-isolate-usb2-port;
      service = config.systemd.services.x1-isolate-usb2-port;
    in
    builtins.elem "multi-user.target" path.wantedBy
    && path.pathConfig.PathExistsGlob == "/sys/class/typec/port0/usb*-port2/disable"
    && service.serviceConfig.Type == "oneshot"
    && service.serviceConfig.RemainAfterExit
    && lib.hasInfix "0000:00:14.0/usb*/*-0:1.0/usb*-port2" service.script
    && lib.hasInfix "0x80000003" service.script;
  compressed-swap =
    config.zramSwap.enable
    && config.zramSwap.algorithm == "zstd"
    && config.zramSwap.memoryPercent == 25
    && config.zramSwap.priority == 100;
  power-policy =
    config.services.power-profiles-daemon.enable
    && !config.services.thermald.enable
    && !config.services.tlp.enable;
  battery-hibernation =
    config.services.upower.criticalPowerAction == "Hibernate"
    && config.services.upower.percentageAction == 7
    && config.services.logind.settings.Login.HandleLidSwitch == "suspend-then-hibernate"
    &&
      lib.hasInfix "[Battery][SuspendAndShutdown]\nSleepMode=3"
        config.environment.etc."xdg/powerdevilrc".text;
  build-limits = config.nix.settings.max-jobs == 2 && config.nix.settings.cores == 4;
  build-limits-overridable = changed.nix.settings.max-jobs == 3 && changed.nix.settings.cores == 2;
  proxy-default = config.networking.proxy.default == "http://127.0.0.1:7890";
  proxy-inheritance = proxyMatches config && proxyMatches changed && proxyMatches protocolProxy;
  proxy-disabled =
    lib.all
      (
        name:
        !(builtins.hasAttr name disabled.environment.sessionVariables)
        && !(builtins.hasAttr name disabled.systemd.services.nix-daemon.environment)
      )
      [
        "http_proxy"
        "https_proxy"
        "all_proxy"
        "ftp_proxy"
        "rsync_proxy"
      ];
  no-protocol-fallback = !(protocolProxy.systemd.services.nix-daemon.environment ? all_proxy);
  nsncd-no-dns-restarts = config.networking.resolvconf.extraConfig == "libc_restart=':'";
  firewall =
    config.networking.nftables.enable
    && config.networking.firewall.enable
    && config.networking.firewall.allowedTCPPorts == [ ]
    && config.networking.firewall.allowedUDPPorts == [ ]
    && config.networking.firewall.trustedInterfaces == [ "lo" ];
  kernel-security =
    config.boot.kernel.sysctl."kernel.kexec_load_disabled" == 1
    && config.boot.kernel.sysctl."kernel.kptr_restrict" == 2
    && config.boot.kernel.sysctl."fs.suid_dumpable" == 0
    && !config.security.protectKernelImage
    && !(builtins.elem "nohibernate" config.boot.kernelParams);
  trusted-users =
    config.nix.settings.trusted-users == [
      "root"
      "mingcheng"
    ];
  docker-loopback =
    config.virtualisation.docker.daemon.settings.ip == "127.0.0.1"
    &&
      config.virtualisation.docker.daemon.settings.default-network-opts.bridge."com.docker.network.bridge.host_binding_ipv4"
      == "127.0.0.1";
}
