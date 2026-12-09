let
  t = import ../lib.nix;
  inherit (t) lib;
  host = t.workstationHost {
    host = "surface-laptop-3";
    customHostName = "custom-surface";
    maxJobs = 1;
    cores = 4;
    overrideMaxJobs = 2;
    overrideCores = 2;
    zramMemoryPercent = 50;
    laptop = true;
  };
  inherit (host) config;
in
t.check "hosts/surface-laptop-3" (
  host.checks
  // {
    no-ryzen-keyboard =
      !(config.services.keyd.keyboards ? "05ac-024f")
      && !(config.environment.etc ? "keyd/05ac-024f.conf");
    user-applications = t.hasPackages config.users.users.mingcheng.packages [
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
      "mise"
      "python3"
      "gnumake"
      "opencode"
    ];
    no-development-toolchain =
      config.programs.nix-ld.enable
      && !config.programs.direnv.enable
      && t.hasPackages config.environment.systemPackages [ "fhs" ]
      && lib.all (name: !(t.hasPackages config.users.users.mingcheng.packages [ name ])) [
        "gcc"
        "cmake"
        "ninja"
        "pkg-config"
        "nixfmt"
        "manix"
        "nix-du"
        "nix-index"
        "nixpkgs-lint"
        "nixpkgs-pytools"
        "nixpkgs-review"
        "shfmt"
        "nushell"
        "powershell"
        "go"
        "gopls"
        "delve"
        "golangci-lint"
        "gotools"
        "rustup"
        "cargo"
      ];
    prebuilt-surface-kernel =
      lib.versions.majorMinor config.boot.kernelPackages.kernel.version == "6.12"
      && config.boot.kernelPatches == [ ]
      && config.boot.kernelPackages.kernel.drvPath == t.pkgs.linuxPackages_6_12.kernel.drvPath
      && builtins.elem "hid_multitouch" config.boot.initrd.availableKernelModules
      && builtins.elem "surface_aggregator" config.boot.initrd.availableKernelModules
      && builtins.elem "surface_hid" config.boot.initrd.availableKernelModules
      && !(builtins.elem "surface_kbd" config.boot.initrd.availableKernelModules)
      && builtins.elem "hid_multitouch" config.boot.kernelModules
      && builtins.elem "surface_aggregator_cdev" config.boot.kernelModules
      && builtins.elem "surface_gpe" config.boot.kernelModules
      && builtins.elem "surface_platform_profile" config.boot.kernelModules
      && t.hasPackages config.environment.systemPackages [ "surface-control" ];
    touchscreen-disabled =
      !config.services.iptsd.enable
      && !config.hardware.sensor.iio.enable
      && builtins.elem "ipts" config.boot.blacklistedKernelModules
      && builtins.elem "ithc" config.boot.blacklistedKernelModules
      && !(builtins.elem "hid_multitouch" config.boot.blacklistedKernelModules)
      && !(builtins.elem "surface_gpe" config.boot.blacklistedKernelModules)
      && lib.hasInfix "ID_INPUT_TOUCHSCREEN" config.services.udev.extraRules
      && lib.hasInfix "ID_INPUT_TABLET" config.services.udev.extraRules
      && lib.hasInfix "LIBINPUT_IGNORE_DEVICE" config.services.udev.extraRules;
    early-graphics = builtins.elem "i915" config.boot.initrd.kernelModules;
    filesystem-loading =
      builtins.elem "f2fs" config.boot.initrd.kernelModules
      && !(builtins.elem "f2fs" config.boot.kernelModules);
    no-unused-kernel-parameters = !(lib.any (lib.hasPrefix "selinux=") config.boot.kernelParams);
    disk-resume =
      config.boot.resumeDevice == "/dev/disk/by-label/test-swap"
      && builtins.elem "mem_sleep_default=s2idle" config.boot.kernelParams;
    power-policy =
      config.services.power-profiles-daemon.enable
      && config.services.thermald.enable
      && config.services.thermald.configFile != null
      && !(lib.any (lib.hasInfix "--adaptive") (
        lib.toList config.systemd.services.thermald.serviceConfig.ExecStart
      ))
      && !config.services.tlp.enable
      && !config.services.fprintd.enable
      && !config.services.hardware.bolt.enable;
  }
)
