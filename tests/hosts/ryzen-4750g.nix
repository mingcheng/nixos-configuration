let
  t = import ../lib.nix;
  inherit (t) lib;
  host = t.workstationHost {
    host = "ryzen-4750g";
    customHostName = "custom-ryzen";
    maxJobs = 4;
    cores = 8;
    overrideMaxJobs = 2;
    overrideCores = 4;
    zramMemoryPercent = 25;
    openSSH = true;
    extraNonGlobalPackages = [
      "amdgpu_top"
      "glmark2"
      "memtest_vulkan"
    ];
  };
  inherit (host) config;
  smartdDisabled = t.eval [
    ../../main.nix
    { services.smartd.enable = false; }
  ];
  smartdOverride = t.eval [
    ../../main.nix
    {
      services.smartd = {
        autodetect = false;
        defaults.monitored = "-H";
        devices = [ { device = "/dev/nvme0"; } ];
      };
    }
  ];
  keyboards = config.services.keyd.keyboards;
  sharedKeyboards = (t.eval [ ../../services/keyd.nix ]).services.keyd.keyboards;
in
t.check "hosts/ryzen-4750g" (
  host.checks
  // {
    usb-function-keys-first = builtins.elem "options hid_apple fnmode=2" (
      lib.splitString "\n" config.boot.extraModprobeConfig
    );
    keyd-shared-rules-preserved =
      builtins.removeAttrs keyboards [ "05ac-024f" ] == sharedKeyboards
      && host.changed.services.keyd.keyboards == keyboards;
    keyd-usb-modifiers-only =
      keyboards."05ac-024f".ids == [ "05ac:024f" ]
      &&
        keyboards."05ac-024f".settings == {
          main = {
            leftalt = "layer(meta)";
            leftmeta = "layer(alt)";
            rightalt = "rightcontrol";
          };
        };
    keyd-managed-usb-config =
      config.services.keyd.enable
      &&
        builtins.elem config.environment.etc."keyd/05ac-024f.conf".source
          config.systemd.services.keyd.restartTriggers;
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

      "amdgpu_top"
      "glmark2"
      "memtest_vulkan"
      "s-tui"
      "stress-ng"
      "vkmark"
    ];
    lts-kernel = lib.versions.majorMinor config.boot.kernelPackages.kernel.version == "6.18";
    amd-platform =
      config.hardware.cpu.amd.updateMicrocode
      && !config.hardware.cpu.intel.updateMicrocode
      && builtins.elem "kvm-amd" config.boot.kernelModules
      && builtins.elem "k10temp" config.boot.kernelModules
      && builtins.elem "asus_wmi_sensors" config.boot.kernelModules
      && builtins.elem "eeepc_wmi" config.boot.blacklistedKernelModules
      && builtins.elem "asus_wmi" config.boot.blacklistedKernelModules
      && builtins.elem "amd_pstate=active" config.boot.kernelParams
      && !(builtins.elem "amd_iommu=on" config.boot.kernelParams)
      && builtins.elem "iommu=pt" config.boot.kernelParams
      && builtins.elem "pcie_aspm=off" config.boot.kernelParams
      && builtins.elem "nvme_core.default_ps_max_latency_us=20000" config.boot.kernelParams
      && builtins.elem "amdgpu.aspm=0" config.boot.kernelParams
      && builtins.elem "amdgpu.runpm=0" config.boot.kernelParams
      && builtins.elem "amdgpu.dcdebugmask=0x2" config.boot.kernelParams
      && builtins.elem "amdgpu.debug_mask=0x4" config.boot.kernelParams
      && !(lib.any (lib.hasPrefix "amdgpu.reset_method=") config.boot.kernelParams)
      && builtins.elem "amdgpu.lockup_timeout=60000,60000,10000,10000" config.boot.kernelParams;
    gpu-clock-gating =
      lib.filter (lib.hasPrefix "amdgpu.ppfeaturemask=") config.boot.kernelParams == [
        "amdgpu.ppfeaturemask=0xfff5baf3"
      ]
      &&
        lib.filter (lib.hasPrefix "amdgpu.cg_mask=") config.boot.kernelParams == [
          "amdgpu.cg_mask=0x1b6a05"
        ]
      && !(lib.any (lib.hasPrefix "amdgpu.pg_mask=") config.boot.kernelParams);
    early-graphics =
      builtins.elem "amdgpu" config.boot.initrd.kernelModules
      && !(builtins.elem "i915" config.boot.initrd.kernelModules)
      && config.hardware.graphics.enable
      && config.hardware.graphics.enable32Bit;
    filesystem-loading =
      builtins.elem "f2fs" config.boot.initrd.kernelModules
      && !(builtins.elem "f2fs" config.boot.kernelModules)
      && !(builtins.elem "btrfs" config.boot.initrd.kernelModules);
    home-btrfs =
      let
        home = config.fileSystems."/home";
      in
      home.fsType == "btrfs"
      && !home.neededForBoot
      && lib.all (opt: builtins.elem opt home.options) [
        "subvol=@home"
        "noatime"
        "compress=zstd:1"
        "discard=async"
      ]
      && lib.filter (lib.hasPrefix "compress") home.options == [ "compress=zstd:1" ];
    backup-disk =
      let
        backup = config.fileSystems."/mnt/backup";
      in
      backup.fsType == "btrfs" && builtins.elem "nofail" backup.options && !backup.neededForBoot;
    home-snapper =
      let
        home = config.services.snapper.configs.home;
      in
      home.SUBVOLUME == "/home"
      && home.TIMELINE_CREATE
      && home.TIMELINE_CLEANUP
      && home.ALLOW_USERS == [ "mingcheng" ]
      && config.services.snapper.persistentTimer
      && builtins.elem "snapper-timeline.service" config.systemd.services.home-snapshot-dirs.requiredBy;
    home-btrbk =
      let
        instance = config.services.btrbk.instances.home;
        service = config.systemd.services.btrbk-home;
      in
      instance.settings.backend == "btrfs-progs"
      && instance.settings.subvolume."/home".target == "/mnt/backup/btrbk"
      && instance.onCalendar == "daily"
      && service.serviceConfig.User == "root"
      && builtins.elem "/mnt/backup" service.unitConfig.RequiresMountsFor
      && config.security.sudo.execWheelOnly;
    btrfs-scrub =
      config.services.btrfs.autoScrub.enable
      &&
        config.services.btrfs.autoScrub.fileSystems == [
          "/home"
          "/mnt/backup"
        ]
      && config.systemd.services."btrfs-scrub@".unitConfig.RequiresMountsFor == "%f"
      && builtins.elem "btrfs-scrub@mnt-backup.timer" config.systemd.targets.timers.wants
      && !(config.systemd.services ? btrfs-scrub-mnt-backup)
      && config.services.fstrim.enable;
    smartd-monitoring =
      config.services.smartd.enable
      && config.services.smartd.autodetect
      &&
        config.services.smartd.defaults.autodetected
        == "-a -n standby,q -W 5,65,75 -s (S/../.././02|L/../../7/04)"
      && config.services.smartd.extraOptions == [ "--savestates=/var/lib/smartd/" ]
      && config.systemd.services.smartd.serviceConfig.StateDirectory == "smartd"
      && config.systemd.services.smartd.serviceConfig.StateDirectoryMode == "0700"
      && builtins.elem "multi-user.target" config.systemd.services.smartd.wantedBy;
    smartd-overridable =
      !smartdDisabled.services.smartd.enable
      && !(smartdDisabled.systemd.services ? smartd)
      && !smartdOverride.services.smartd.autodetect
      && smartdOverride.services.smartd.defaults.monitored == "-H"
      && (builtins.head smartdOverride.services.smartd.devices).device == "/dev/nvme0";
    no-unused-kernel-parameters =
      lib.all (
        param: !(lib.hasPrefix "amdgpu.bapm=" param) && !(lib.hasPrefix "selinux=" param)
      ) config.boot.kernelParams
      && !(builtins.elem "selinux" config.security.lsm);
    no-disk-hibernation =
      config.boot.resumeDevice == ""
      && config.systemd.sleep.settings.Sleep.AllowSuspend
      && !config.systemd.sleep.settings.Sleep.AllowHibernation
      && !config.systemd.sleep.settings.Sleep.AllowSuspendThenHibernate;
    power-policy =
      config.powerManagement.enable
      && config.services.power-profiles-daemon.enable
      && !config.services.thermald.enable
      && !config.services.tlp.enable
      && !config.services.fprintd.enable
      && !config.services.hardware.bolt.enable;
    desktop-services =
      config.hardware.bluetooth.enable
      && config.services.apcupsd.enable
      && config.services.openssh.enable
      && config.services.openssh.openFirewall
      && config.virtualisation.libvirtd.enable;
  }
)
