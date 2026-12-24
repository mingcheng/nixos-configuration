let
  t = import ../lib.nix;
  inherit (t) lib pkgs;
  desktop = t.eval [
    ../../profiles/desktop.nix
    {
      networking.hostName = "desktop-test";
      workstation.users = [ "alice" ];
      users.users.alice.isNormalUser = true;
      swapDevices = lib.mkForce [ ];
    }
  ];
  desktopXorg = t.eval [
    ../../profiles/desktop.nix
    { services.xserver.enable = true; }
  ];
  cargoLink = "L %h/.cargo/config.toml - - - - /etc/cargo/mainland.toml";
  network = t.eval [
    ../../profiles/network.nix
    {
      networking.hostName = "network-test";
      swapDevices = lib.mkForce [ ];
    }
  ];
  laptop = t.eval [
    ../../profiles/laptop.nix
    {
      networking.hostName = "laptop-test";
      workstation.users = [ "carol" ];
      users.users.carol.isNormalUser = true;
    }
  ];
  laptopDevelop = t.eval [
    ../../profiles/laptop.nix
    ../../profiles/develop.nix
    {
      networking.hostName = "laptop-develop-test";
      workstation.users = [ "dave" ];
      users.users.dave.isNormalUser = true;
    }
  ];
  workstation = t.eval [
    ../../profiles/workstation.nix
    {
      networking.hostName = "workstation-test";
      workstation.users = [ "bob" ];
      users.users.bob.isNormalUser = true;
      boot.kernelPackages = pkgs.linuxPackages;
      boot.initrd.kernelModules = [ "amdgpu" ];
      hardware.cpu.amd.updateMicrocode = true;
      swapDevices = lib.mkForce [ ];
      nix.settings = {
        max-jobs = 6;
        cores = 2;
      };
    }
  ];
  workstationDevelop = t.eval [
    ../../profiles/workstation.nix
    ../../profiles/develop.nix
    {
      networking.hostName = "workstation-develop-test";
      workstation.users = [ "eve" ];
      users.users.eve.isNormalUser = true;
      swapDevices = lib.mkForce [ ];
      nix.gc.randomizedDelaySec = "0";
      virtualisation.docker.autoPrune.randomizedDelaySec = "5min";
    }
  ];
  noHostPolicy =
    config:
    !(config.users.users ? mingcheng)
    && !(config.environment.variables ? NIX_BUILD_HOST)
    && !config.boot.loader.systemd-boot.enable
    && !config.zramSwap.enable
    && !config.services.fprintd.enable
    && !config.services.hardware.bolt.enable
    && !config.hardware.cpu.intel.updateMicrocode
    && lib.all (name: !(builtins.elem name config.boot.kernelParams)) [
      "mem_sleep_default=deep"
      "intel_iommu=on"
      "i915.enable_psr=0"
    ]
    &&
      lib.sort builtins.lessThan config.nix.settings.trusted-users == [
        "@wheel"
        "root"
      ];
in
t.check "modules/workstation" {
  desktop-evaluates = t.validSystem desktop;
  network-evaluates = t.validSystem network;
  laptop-evaluates = t.validSystem laptop;
  laptop-develop-evaluates = t.validSystem laptopDevelop;
  workstation-evaluates = t.validSystem workstation;
  workstation-develop-evaluates = t.validSystem workstationDevelop;
  ipv6-disabled =
    !desktop.networking.enableIPv6
    && !network.networking.enableIPv6
    && !laptop.networking.enableIPv6
    && !workstation.networking.enableIPv6;
  network-profile =
    network.nix.gc.automatic
    && network.boot.kernel.sysctl."net.ipv4.tcp_congestion_control" == "bbr"
    && network.networking.useDHCP
    && !network.networking.enableIPv6
    && network.services.fstrim.enable
    && network.services.openssh.enable
    && network.services.timesyncd.enable
    && network.programs.mtr.enable
    && network.programs.bat.enable
    && network.programs.tmux.enable
    && network.programs.neovim.enable
    && network.environment.shellAliases.ll == "ls -l"
    && !network.services.displayManager.enable
    && !(network ? workstation)
    && t.hasPackages network.environment.systemPackages [
      "git"
      "bind"
      "curl"
      "ethtool"
      "inetutils"
      "iperf"
      "iproute2"
      "netcat-gnu"
      "nmap"
      "socat"
      "tcpdump"
      "wget"
      "btop"
      "fd"
      "file"
      "htop"
      "jq"
      "psmisc"
      "lsof"
      "pciutils"
      "ripgrep"
      "sysstat"
      "tree"
      "unzip"
      "usbutils"
      "yq"
    ];
  desktop-composition =
    desktop.nix.gc.automatic
    && !desktop.services.xserver.enable
    && desktopXorg.services.xserver.enable
    && desktop.programs.xwayland.enable
    && desktop.services.dbus.implementation == "broker"
    && desktop.services.desktopManager.plasma6.enable
    && desktop.services.displayManager.sddm.wayland.enable
    && desktop.services.displayManager.sddm.wayland.compositor == "kwin"
    && desktop.xdg.portal.xdgOpenUsePortal
    && desktop.services.pipewire.enable
    && !desktop.services.printing.enable
    && desktop.services.keyd.enable
    && desktop.i18n.inputMethod.enable
    && desktop.networking.networkmanager.enable
    && desktop.networking.nftables.enable
    && !desktop.networking.useDHCP
    && desktop.boot.supportedFilesystems.cifs
    && !desktop.services.samba.enable
    && desktop.environment.etc ? "samba/smb.conf"
    && desktop.security.wrappers."mount.cifs".setuid
    && t.hasPackages desktop.environment.systemPackages [
      "samba"
      "cifs-utils"
      "kio-extras"
      "kio-fuse"
    ];
  desktop-user-applications =
    t.hasPackages desktop.users.users.alice.packages [
      "vscode"
      "konsole"
      "dolphin"
    ]
    && desktop.systemd.user.tmpfiles.users.alice.rules == [ cargoLink ];
  development-is-opt-in =
    !desktop.virtualisation.docker.enable
    && !desktop.services.adguardhome.enable
    && !desktop.services.mihomo.enable
    && desktop.networking.proxy.default == null
    && !(desktop.systemd.services.nix-daemon.environment ? http_proxy)
    && !desktop.programs.nix-ld.enable
    && !(t.hasPackages desktop.users.users.alice.packages [ "cmake" ]);
  cleanup-timers =
    lib.all
      (
        name:
        let
          timer = workstation.systemd.timers.${name}.timerConfig;
        in
        timer.Persistent && timer.RandomizedDelaySec == "30min"
      )
      [
        "nix-gc"
        "docker-prune"
      ]
    && workstationDevelop.systemd.timers.nix-gc.timerConfig.RandomizedDelaySec == "0"
    && workstationDevelop.systemd.timers.docker-prune.timerConfig.RandomizedDelaySec == "5min";
  laptop-services-and-packages =
    laptop.virtualisation.docker.enable
    && laptop.services.adguardhome.enable
    && laptop.services.mihomo.enable
    && laptop.networking.proxy.default == "http://127.0.0.1:7890"
    && laptop.powerManagement.enable
    && laptop.services.power-profiles-daemon.enable
    && laptop.boot.resumeDevice == "/dev/disk/by-label/test-swap"
    && laptop.services.keyd.enable
    && laptop.services.fstrim.enable
    && laptop.services.timesyncd.enable
    && !laptop.programs.nix-ld.enable
    && !laptop.programs.direnv.enable
    && t.hasPackages laptop.users.users.carol.packages [
      "vscode"
      "konsole"
      "dolphin"
      "fastfetch"
      "htop"
      "btop"
      "gnupg"
      "stow"
      "zoxide"
      "jq"
      "aria2"
      "syncthing"
    ]
    && lib.all (name: !(t.hasPackages laptop.users.users.carol.packages [ name ])) [
      "gnumake"
      "gcc"
      "cmake"
      "ninja"
      "mise"
      "nixfmt"
      "powershell"
      "opencode"
      "go"
      "gopls"
      "delve"
      "golangci-lint"
      "gotools"
      "rustup"
      "cargo"
    ];
  laptop-develop-overlay =
    laptopDevelop.programs.nix-ld.enable
    && laptopDevelop.programs.direnv.enable
    && lib.hasInfix "$HOME/go}/bin" laptopDevelop.environment.extraInit
    && laptopDevelop.environment.sessionVariables.RUSTC_VERSION == "stable"
    && laptopDevelop.environment.sessionVariables ? LIBCLANG_PATH
    && t.hasPackages laptopDevelop.users.users.dave.packages [
      "vscode"
      "konsole"
      "fastfetch"
      "gnumake"
      "cmake"
      "mise"
      "nixfmt"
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
  workstation-services =
    workstation.virtualisation.docker.enable
    && workstation.services.adguardhome.enable
    && workstation.services.mihomo.enable
    && workstation.networking.proxy.default == "http://127.0.0.1:7890"
    && !workstation.programs.nix-ld.enable
    && !workstation.programs.direnv.enable
    && workstation.services.keyd.enable
    && workstation.services.fstrim.enable
    && workstation.services.timesyncd.enable;
  workstation-user-applications = t.hasPackages workstation.users.users.bob.packages [
    "vscode"
    "konsole"
    "fastfetch"
    "htop"
    "btop"
    "gnupg"
    "stow"
    "zoxide"
    "jq"
    "aria2"
    "syncthing"
  ];
  workstation-develop-overlay =
    workstationDevelop.programs.nix-ld.enable
    && workstationDevelop.programs.direnv.enable
    && lib.hasInfix "$HOME/go}/bin" workstationDevelop.environment.extraInit
    && workstationDevelop.environment.sessionVariables.RUSTC_VERSION == "stable"
    && workstationDevelop.environment.sessionVariables ? LIBCLANG_PATH
    && t.hasPackages workstationDevelop.users.users.eve.packages [
      "vscode"
      "konsole"
      "fastfetch"
      "htop"
      "btop"
      "gnumake"
      "cmake"
      "mise"
      "nixfmt"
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
  cursor-remains-disabled =
    !(t.hasPackages desktop.users.users.alice.packages [ "cursor" ])
    && !(t.hasPackages workstation.users.users.bob.packages [ "cursor" ])
    && !(t.hasPackages workstationDevelop.users.users.eve.packages [ "cursor" ]);
  # NixOS adds a helper package for per-user tmpfiles rules (the Cargo mirror
  # link); it ships no binaries, so skip it when checking application order.
  cli-package-precedence =
    let
      firstApplication =
        packages:
        lib.findFirst (name: !(lib.hasPrefix "nixos-user-tmpfiles.d-" name)) null (
          map lib.getName packages
        );
    in
    firstApplication workstationDevelop.users.users.eve.packages == "gnumake"
    && firstApplication laptopDevelop.users.users.dave.packages == "gnumake";
  applications-not-global =
    lib.all (name: !(t.hasPackages workstationDevelop.environment.systemPackages [ name ]))
      [
        "vscode"
        "cursor"
        "konsole"
        "fastfetch"
        "cmake"
        "go"
        "rustup"
      ];
  maintenance-tools = t.hasPackages workstation.environment.systemPackages [
    "ethtool"
    "nvme-cli"
    "smartmontools"
    "file"
  ];
  shared-security =
    workstation.networking.nftables.enable
    && workstation.networking.firewall.enable
    && workstation.networking.firewall.allowedTCPPorts == [ ]
    && workstation.networking.firewall.allowPing
    && workstation.nix.settings.sandbox
    && workstation.boot.kernel.sysctl."kernel.kexec_load_disabled" == 1
    && workstation.boot.kernel.sysctl."kernel.kptr_restrict" == 2
    && workstation.boot.kernel.sysctl."fs.suid_dumpable" == 0
    && workstation.systemd.coredump.settings.Coredump.Storage == "none"
    && workstation.virtualisation.docker.daemon.settings.ip == "127.0.0.1";
  host-policy-isolation =
    noHostPolicy desktop
    && desktop.boot.resumeDevice == ""
    && !desktop.services.thermald.enable
    && noHostPolicy network
    && !network.services.thermald.enable
    && noHostPolicy laptop
    && noHostPolicy laptopDevelop
    && noHostPolicy workstation
    && workstation.boot.resumeDevice == ""
    && !workstation.services.thermald.enable
    && noHostPolicy workstationDevelop
    && workstationDevelop.boot.resumeDevice == ""
    && !workstationDevelop.services.thermald.enable;
  host-hardware-selection =
    workstation.hardware.cpu.amd.updateMicrocode
    && builtins.elem "amdgpu" workstation.boot.initrd.kernelModules
    && !(builtins.elem "i915" workstation.boot.initrd.kernelModules)
    && workstation.boot.kernelPackages.kernel.drvPath == pkgs.linuxPackages.kernel.drvPath;
  host-build-capacity = workstation.nix.settings.max-jobs == 6 && workstation.nix.settings.cores == 2;
  no-implicit-privileges = workstation.users.users.bob.extraGroups == [ ];
}
