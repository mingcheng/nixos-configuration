let
  t = import ../lib.nix;
  inherit (t) lib;
  host = t.workstationHost {
    host = "x1-carbon-8th";
    customHostName = "custom-x1";
    maxJobs = 2;
    cores = 4;
    overrideMaxJobs = 3;
    overrideCores = 2;
    zramMemoryPercent = 25;
    laptop = true;
  };
  inherit (host) config;
in
t.check "hosts/x1-carbon-8th" (
  host.checks
  // {
    no-ryzen-keyboard =
      !(config.services.keyd.keyboards ? "05ac-024f")
      && !(config.environment.etc ? "keyd/05ac-024f.conf");
    fingerprint-reader-disabled = lib.hasInfix ''ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="06cb", ATTR{idProduct}=="00bd", ATTR{authorized}="0"'' config.services.udev.extraRules;
    fingerprint-auth-disabled =
      !config.services.fprintd.enable
      && lib.all (pam: !(lib.hasInfix "pam_fprintd.so" pam.text)) (
        builtins.attrValues config.security.pam.services
      );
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
    lts-kernel = lib.versions.majorMinor config.boot.kernelPackages.kernel.version == "6.12";
    early-graphics = builtins.elem "i915" config.boot.initrd.kernelModules;
    filesystem-loading =
      builtins.elem "f2fs" config.boot.initrd.kernelModules
      && !(builtins.elem "f2fs" config.boot.kernelModules);
    no-unused-kernel-parameters =
      !(lib.any (
        param: lib.hasPrefix "selinux=" param || lib.hasPrefix "fsck." param
      ) config.boot.kernelParams);
    disk-resume = config.boot.resumeDevice == "/dev/disk/by-label/test-swap";
    power-policy =
      config.services.power-profiles-daemon.enable
      && !config.services.thermald.enable
      && !config.services.tlp.enable;
  }
)
