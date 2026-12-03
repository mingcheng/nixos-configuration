let
  system = "x86_64-linux";
  pkgs = import <nixpkgs> {
    inherit system;
    config.allowUnfree = false;
  };
  inherit (pkgs) lib;

  eval =
    modules:
    (import <nixpkgs/nixos/lib/eval-config.nix> {
      inherit system;
      modules = [
        {
          nixpkgs.config.allowUnfree = lib.mkDefault false;
          system.stateVersion = "26.05";
          boot.loader.grub.enable = lib.mkDefault false;
          fileSystems = {
            "/" = {
              device = lib.mkDefault "/dev/disk/by-label/test-root";
              fsType = lib.mkDefault "ext4";
            };
            "/boot" = {
              device = lib.mkDefault "/dev/disk/by-label/test-efi";
              fsType = lib.mkDefault "vfat";
            };
            "/efi" = {
              device = lib.mkDefault "/dev/disk/by-label/test-efi";
              fsType = lib.mkDefault "vfat";
            };
          };
          swapDevices = lib.mkDefault [ { device = "/dev/disk/by-label/test-swap"; } ];
        }
      ]
      ++ modules;
    }).config;

  check =
    suite: tests:
    let
      failures = builtins.attrNames (lib.filterAttrs (_: passed: !passed) tests);
    in
    if failures == [ ] then
      {
        inherit suite;
        passed = builtins.attrNames tests;
      }
    else
      throw "${suite}: failed checks: ${lib.concatStringsSep ", " failures}";

  validSystem =
    config:
    builtins.seq config.system.build.toplevel.drvPath (
      if config.warnings == [ ] then
        true
      else
        throw "Unexpected NixOS warnings: ${lib.concatStringsSep "; " config.warnings}"
    );

  hasPackages =
    packages: names:
    let
      installed = map lib.getName packages;
    in
    lib.all (name: builtins.elem name installed) names;

  workstationHost =
    {
      host,
      customHostName,
      maxJobs,
      cores,
      overrideMaxJobs,
      overrideCores,
      zramMemoryPercent,
      openSSH ? false,
      laptop ? false,
      extraNonGlobalPackages ? [ ],
    }:
    let
      sources = import ../sources.nix;
      config = eval [ ../main.nix ];
      changed = eval [
        ../main.nix
        {
          networking.hostName = customHostName;
          networking.proxy = {
            default = "http://proxy.example.test:3128";
            noProxy = "localhost,.example.test";
          };
          nix.settings = {
            max-jobs = overrideMaxJobs;
            cores = overrideCores;
          };
        }
      ];
      disabled = eval [
        ../main.nix
        {
          networking.proxy = {
            default = null;
            noProxy = "";
          };
        }
      ];
      protocolProxy = eval [
        ../main.nix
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
    {
      inherit config changed;
      checks = {
        evaluates = validSystem config;
        selection =
          config.networking.hostName == host && config.environment.variables.NIX_BUILD_HOST == host;
        host-name-override =
          changed.networking.hostName == customHostName
          && changed.environment.variables.NIX_BUILD_HOST == host;
        shared-profile = config.nix.gc.automatic && config.time.timeZone == "Asia/Shanghai";
        online_hosts = lib.all (
          url: builtins.elem (toString (builtins.fetchurl url)) (map toString config.networking.hostFiles)
        ) sources.hosts;
        selected-user = config.workstation.users == [ "mingcheng" ];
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
          && hasPackages config.xdg.portal.extraPortals [
            "xdg-desktop-portal-kde"
            "xdg-desktop-portal-gtk"
          ];
        all-shared-applications-assigned = lib.all (
          package:
          builtins.elem package.outPath (
            map (installed: installed.outPath) config.users.users.mingcheng.packages
          )
        ) config.workstation.userPackages;
        cursor-remains-disabled = !(hasPackages config.users.users.mingcheng.packages [ "cursor" ]);
        applications-not-global =
          lib.all (name: !(hasPackages config.environment.systemPackages [ name ]))
            (
              [
                "vscode"
                "cursor"
                "fastfetch"
                "konsole"
              ]
              ++ extraNonGlobalPackages
            );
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
        compressed-swap =
          config.zramSwap.enable
          && config.zramSwap.algorithm == "zstd"
          && config.zramSwap.memoryPercent == zramMemoryPercent
          && config.zramSwap.priority == 100
          && config.boot.kernel.sysctl."vm.swappiness" == 100
          && config.boot.kernel.sysctl."vm.page-cluster" == 0
          && config.boot.kernel.sysctl."vm.dirty_ratio" == 10
          && config.boot.kernel.sysctl."vm.dirty_background_ratio" == 5;
        build-limits = config.nix.settings.max-jobs == maxJobs && config.nix.settings.cores == cores;
        build-limits-overridable =
          changed.nix.settings.max-jobs == overrideMaxJobs && changed.nix.settings.cores == overrideCores;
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
          &&
            config.networking.firewall.allowedTCPPorts
            == (if openSSH then config.services.openssh.ports else [ ])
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
      // lib.optionalAttrs laptop {
        battery-hibernation =
          config.services.upower.criticalPowerAction == "Hibernate"
          && config.services.upower.percentageAction == 7
          && config.services.logind.settings.Login.HandleLidSwitch == "suspend-then-hibernate"
          &&
            lib.hasInfix "[Battery][SuspendAndShutdown]\nSleepMode=3"
              config.environment.etc."xdg/powerdevilrc".text;
      };
    };
in
{
  inherit
    lib
    pkgs
    eval
    check
    validSystem
    hasPackages
    workstationHost
    ;
}
