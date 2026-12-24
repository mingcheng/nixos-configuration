let
  t = import ../lib.nix;
  customUpsConfig = ''
    UPSTYPE usb
    NETSERVER off
  '';
  config = t.eval [
    ../../services/adguard.nix
    ../../services/apcupsd.nix
    ../../services/bluetooth.nix
    ../../services/fstrim.nix
    ../../services/keyd.nix
    ../../services/libvirtd.nix
    ../../services/mihomo.nix
    ../../services/nfs.nix
    ../../services/pipewire.nix
    ../../services/postgresql.nix
    ../../services/prometheus.nix
    ../../services/qbittorrent.nix
    ../../services/resolved.nix
    ../../services/samba-client.nix
    ../../services/samba.nix
    ../../services/sshd.nix
    ../../services/syncthing.nix
    ../../services/timesyncd.nix
    {
      workstation.users = [ "mingcheng" ];
      users.users.mingcheng.isNormalUser = true;
    }
  ];
  changed = t.eval [
    ../../services/adguard.nix
    ../../services/apcupsd.nix
    ../../services/fstrim.nix
    ../../services/mihomo.nix
    ../../services/qbittorrent.nix
    ../../services/resolved.nix
    ../../services/samba-client.nix
    ../../services/samba.nix
    ../../services/sshd.nix
    ../../services/syncthing.nix
    {
      workstation.users = [ "mingcheng" ];
      users.users.mingcheng = {
        isNormalUser = true;
        linger = true;
      };
      networking = {
        nameservers = [ "9.9.9.9" ];
        networkmanager.insertNameservers = [ "9.9.9.9" ];
        proxy.noProxy = "localhost";
      };
      services.adguardhome = {
        allowDHCP = true;
        openFirewall = true;
        mutableSettings = false;
        settings = {
          http.address = "0.0.0.0:3001";
          dhcp.enabled = true;
          dns = {
            bind_hosts = [ "0.0.0.0" ];
            port = 5353;
            aaaa_disabled = false;
            bootstrap_dns = [ "1.1.1.1" ];
            upstream_dns = [ "https://cloudflare-dns.com/dns-query" ];
            fallback_dns = [
              "tls://dns.example.test:853"
              "1.1.1.1"
            ];
          };
          filters = [ ];
        };
      };
      services.apcupsd.configText = customUpsConfig;
      systemd.services.apcupsd.serviceConfig.Restart = "no";
      services.resolved.settings.Resolve = {
        DNS = [ "9.9.9.9" ];
        FallbackDNS = [ "223.5.5.5" ];
        Domains = [ "~example.test" ];
        DNSOverTLS = "opportunistic";
        DNSStubListener = "yes";
      };
      services.mihomo = {
        configFile = "/srv/mihomo/config.yaml";
        tunMode = false;
        processesInfo = true;
        webui = null;
        localSettings = {
          mixed-port = 1080;
          dns.listen = "127.0.0.1:5353";
        };
      };
      systemd.user.services.syncthing = {
        unitConfig.ConditionUser = "custom";
        serviceConfig.ExecStart = "/srv/syncthing/bin/syncthing --no-browser";
      };
      services.fstrim.enable = false;
      services.qbittorrent = {
        user = "downloads";
        group = "downloads";
        profileDir = "/srv/downloads";
        webuiPort = 9090;
      };
      services.samba.settings.global = {
        interfaces = "enp1s0";
        workgroup = "HOMELAB";
        "client min protocol" = "SMB3";
      };
      services.openssh = {
        openFirewall = true;
        settings = {
          MaxAuthTries = 5;
          MaxStartups = "20:30:60";
          LogLevel = "INFO";
        };
      };
    }
  ];
  disabled = t.eval [
    ../../services/adguard.nix
    ../../services/apcupsd.nix
    ../../services/libvirtd.nix
    ../../services/mihomo.nix
    ../../services/resolved.nix
    ../../services/samba-client.nix
    ../../services/syncthing.nix
    {
      services.adguardhome.enable = false;
      services.apcupsd.enable = false;
      services.mihomo.enable = false;
      virtualisation.libvirtd.enable = false;
    }
  ];
  resolverDisabled = t.eval [
    ../../services/adguard.nix
    ../../services/resolved.nix
    {
      services.resolved.enable = false;
      # DNS defaults to networking.nameservers even when resolved is off.
      services.resolved.settings.Resolve.DNS = [ "192.0.2.53" ];
    }
  ];
  ssh = config.services.openssh.settings;
  adguard = config.services.adguardhome;
  hasUpsLine = line: builtins.elem line (t.lib.splitString "\n" config.services.apcupsd.configText);
  mihomo = config.services.mihomo;
  syncthingSvc = config.systemd.user.services.syncthing;
in
t.check "modules/services" {
  evaluates =
    t.validSystem config
    && t.validSystem changed
    && t.validSystem disabled
    && t.validSystem resolverDisabled;
  adguard-system-service =
    adguard.enable
    && !adguard.allowDHCP
    && !adguard.settings.dhcp.enabled
    && !adguard.openFirewall
    && adguard.mutableSettings
    && adguard.host == null
    && adguard.port == null
    && adguard.settings.http.address == "127.0.0.1:9527"
    && adguard.settings.dns.bind_hosts == [ "127.0.0.1" ]
    && adguard.settings.dns.port == 53
    && adguard.settings.dns.aaaa_disabled
    &&
      map (f: f.name) adguard.settings.filters == [
        "AdGuard DNS filter"
        "AdAway Default Blocklist"
        "Steven Black's List"
        "CHN: anti-AD"
        "CHN: AdRules DNS List"
      ]
    && t.lib.all (f: f.enabled) adguard.settings.filters
    && config.networking.nameservers == [ "127.0.0.1" ]
    && config.networking.networkmanager.insertNameservers == [ "127.0.0.1" ]
    && config.services.resolved.settings.Resolve.DNS == [ "127.0.0.1" ]
    &&
      config.systemd.services.adguardhome.serviceConfig.AmbientCapabilities == [
        "CAP_NET_BIND_SERVICE"
      ];
  adguard-overridable =
    !changed.services.adguardhome.allowDHCP
    && !changed.services.adguardhome.settings.dhcp.enabled
    && !changed.services.adguardhome.openFirewall
    && changed.services.adguardhome.mutableSettings
    && changed.services.adguardhome.host == null
    && changed.services.adguardhome.port == null
    && changed.services.adguardhome.settings.http.address == "127.0.0.1:9527"
    && changed.services.adguardhome.settings.dns.bind_hosts == [ "127.0.0.1" ]
    && changed.services.adguardhome.settings.dns.port == 53
    && changed.services.adguardhome.settings.dns.aaaa_disabled
    && changed.services.adguardhome.settings.dns.bootstrap_dns == [ "1.1.1.1" ]
    &&
      changed.services.adguardhome.settings.dns.upstream_dns == [
        "https://cloudflare-dns.com/dns-query"
      ]
    && changed.services.adguardhome.settings.filters == [ ]
    && changed.networking.nameservers == [ "127.0.0.1" ]
    && changed.networking.networkmanager.insertNameservers == [ "127.0.0.1" ]
    && changed.services.resolved.settings.Resolve.DNS == [ "127.0.0.1" ]
    && !disabled.services.adguardhome.enable
    && disabled.networking.nameservers == [ ]
    && disabled.networking.networkmanager.insertNameservers == [ ]
    && disabled.services.resolved.settings.Resolve.DNS == [ ]
    && disabled.environment.etc."resolv.conf".source == "/run/systemd/resolve/stub-resolv.conf";
  mihomo-system-service =
    let
      defaultFile = config.systemd.tmpfiles.settings.mihomo."/etc/mihomo.yaml".f;
      svcCfg = config.systemd.services.mihomo.serviceConfig;
    in
    mihomo.enable
    && mihomo.configFile == "/etc/mihomo.yaml"
    && mihomo.tunMode
    && !mihomo.processesInfo
    && mihomo.webui == t.pkgs.metacubexd
    && mihomo.localSettings.mixed-port == 7890
    && mihomo.localSettings.bind-address == "127.0.0.1"
    && !mihomo.localSettings.allow-lan
    && mihomo.localSettings.external-controller == "127.0.0.1:9090"
    && mihomo.localSettings.dns.enable
    && mihomo.localSettings.dns.listen == "127.0.0.1:1053"
    && builtins.elem "dns.alidns.com" mihomo.localSettings.dns.fake-ip-filter
    && builtins.elem "doh.pub" mihomo.localSettings.dns.fake-ip-filter
    && !(mihomo.localSettings.dns ? nameserver)
    && mihomo.localSettings.sniffer.enable
    && mihomo.localSettings.tun.enable
    && mihomo.localSettings.tun.stack == "gvisor"
    && config.networking.proxy.default == "http://127.0.0.1:7890"
    && config.networking.proxy.noProxy == "127.0.0.1,localhost,internal.domain"
    && defaultFile.mode == "0600"
    && t.lib.hasInfix "mixed-port: 7890" defaultFile.argument
    && t.lib.hasInfix "bind-address: 127.0.0.1" defaultFile.argument
    && t.lib.hasInfix "mode: direct" defaultFile.argument
    && t.lib.hasInfix "- MATCH,DIRECT" defaultFile.argument
    && builtins.elem "mihomo-ensure-config.service" config.systemd.services.mihomo.wants
    && builtins.elem "mihomo-ensure-config.service" config.systemd.services.mihomo.after
    && builtins.elem "adguardhome.service" config.systemd.services.mihomo.after
    && t.lib.hasSuffix "systemd-tmpfiles --create mihomo.conf" config.systemd.services.mihomo-ensure-config.serviceConfig.ExecStart
    && svcCfg.LoadCredential == "config.yaml:/etc/mihomo.yaml"
    && svcCfg.RuntimeDirectory == "mihomo"
    && svcCfg.RuntimeDirectoryMode == "0700"
    && svcCfg.Restart == "on-failure"
    && t.lib.hasInfix "mihomo-merge-config" svcCfg.ExecStartPre
    && t.lib.hasInfix "\${RUNTIME_DIRECTORY}/config.yaml" svcCfg.ExecStart
    && config.systemd.paths.mihomo.pathConfig.PathChanged == "/etc/mihomo.yaml"
    && config.systemd.paths.mihomo.pathConfig.Unit == "mihomo-reload.service"
    && t.lib.hasInfix "try-restart mihomo.service" config.systemd.services.mihomo-reload.serviceConfig.ExecStart
    &&
      svcCfg.AmbientCapabilities == [
        "CAP_NET_ADMIN"
      ];
  mihomo-bootstrap-dns =
    let
      dns = mihomo.localSettings.dns;
      changedFilter = changed.services.mihomo.localSettings.dns.fake-ip-filter;
    in
    dns.fake-ip-filter-mode == "blacklist"
    && t.lib.all (server: builtins.elem server dns.fake-ip-filter) config.services.timesyncd.servers
    && builtins.elem "cloudflare-dns.com" changedFilter
    && builtins.elem "dns.example.test" changedFilter
    && !(builtins.elem "1.1.1.1" changedFilter)
    && !(builtins.elem "https://cloudflare-dns.com/dns-query" changedFilter);
  mihomo-overridable =
    changed.services.mihomo.configFile == "/srv/mihomo/config.yaml"
    && changed.systemd.tmpfiles.settings.mihomo."/srv/mihomo/config.yaml".f.mode == "0600"
    &&
      t.lib.hasInfix "mixed-port: 1080"
        changed.systemd.tmpfiles.settings.mihomo."/srv/mihomo/config.yaml".f.argument
    && changed.networking.proxy.default == "http://127.0.0.1:1080"
    && changed.networking.proxy.noProxy == "localhost"
    && !changed.services.mihomo.tunMode
    && changed.services.mihomo.processesInfo
    && changed.services.mihomo.webui == null
    && changed.services.mihomo.localSettings.mixed-port == 1080
    && changed.services.mihomo.localSettings.dns.listen == "127.0.0.1:5353"
    && changed.services.mihomo.localSettings.tun == { enable = false; }
    && !(changed.services.mihomo.localSettings ? sniffer)
    && !(changed.services.mihomo.localSettings ? external-controller)
    && changed.systemd.paths.mihomo.pathConfig.PathChanged == "/srv/mihomo/config.yaml"
    &&
      changed.systemd.services.mihomo.serviceConfig.AmbientCapabilities == [
        "CAP_DAC_READ_SEARCH"
        "CAP_SYS_PTRACE"
      ]
    && !disabled.services.mihomo.enable
    && disabled.networking.proxy.default == null
    && !(disabled.systemd.services ? mihomo)
    && !(disabled.systemd.services ? mihomo-ensure-config)
    && !(disabled.systemd.services ? mihomo-reload)
    && !(disabled.systemd.paths ? mihomo)
    && !(disabled.systemd.tmpfiles.settings ? mihomo);
  syncthing-user-service =
    config.users.users.mingcheng.linger == false
    && t.hasPackages config.users.users.mingcheng.packages [ "syncthing" ]
    && !(t.hasPackages config.environment.systemPackages [ "syncthing" ])
    && syncthingSvc.wantedBy == [ "default.target" ]
    && syncthingSvc.unitConfig.ConditionUser == "mingcheng"
    && syncthingSvc.environment.STNORESTART == "yes"
    && syncthingSvc.environment.STNOUPGRADE == "yes"
    && t.lib.hasInfix "--no-browser" syncthingSvc.serviceConfig.ExecStart
    && t.lib.hasInfix "--gui-address=127.0.0.1:8384" syncthingSvc.serviceConfig.ExecStart
    && t.lib.hasInfix "--config=%h/Syncthing/config" syncthingSvc.serviceConfig.ExecStart
    && t.lib.hasInfix "--data=%h/Syncthing/config" syncthingSvc.serviceConfig.ExecStart
    && syncthingSvc.serviceConfig.Restart == "on-failure";
  syncthing-overridable =
    changed.users.users.mingcheng.linger == true
    && changed.systemd.user.services.syncthing.unitConfig.ConditionUser == "custom"
    &&
      changed.systemd.user.services.syncthing.serviceConfig.ExecStart
      == "/srv/syncthing/bin/syncthing --no-browser";
  syncthing-requires-selected-users =
    disabled.workstation.users == [ ]
    && !(disabled.systemd.user.services ? syncthing)
    && !(disabled.users.users ? mingcheng)
    && disabled.workstation.userPackages == [ ];
  ups-local-usb =
    config.services.apcupsd.enable
    && t.lib.all hasUpsLine [
      "UPSTYPE usb"
      "DEVICE"
      "UPSMODE disable"
      "NETSERVER on"
      "NISIP 127.0.0.1"
      "NISPORT 3551"
    ];
  ups-outage-policy = t.lib.all hasUpsLine [
    "ONBATTERYDELAY 15"
    "BATTERYLEVEL 30"
    "MINUTES 5"
    "TIMEOUT 0"
    "NOLOGON disable"
  ];
  ups-monitor-recovery =
    config.systemd.services.apcupsd.serviceConfig.Restart == "on-failure"
    && config.systemd.services.apcupsd.serviceConfig.RestartSec == "10s"
    && (config.systemd.services.apcupsd-killpower.serviceConfig.Restart or "no") == "no";
  ups-overridable =
    changed.services.apcupsd.configText == customUpsConfig
    && changed.systemd.services.apcupsd.serviceConfig.Restart == "no"
    && !(disabled.systemd.services ? apcupsd)
    && !(disabled.systemd.services ? apcupsd-killpower);
  bluetooth =
    config.hardware.bluetooth.enable
    && config.hardware.bluetooth.powerOnBoot
    && config.services.blueman.enable;
  trim-overridable = config.services.fstrim.enable && !changed.services.fstrim.enable;
  keyd = config.services.keyd.enable;
  virtualisation =
    config.virtualisation.libvirtd.enable
    && !config.virtualisation.libvirtd.qemu.runAsRoot
    && config.environment.variables.LIBVIRT_DEFAULT_URI == "qemu:///system";
  virtualisation-disabled =
    !disabled.virtualisation.libvirtd.enable && !(disabled.environment.variables ? LIBVIRT_DEFAULT_URI);
  nfs =
    config.services.nfs.server.enable
    && config.fileSystems."/public".device == "/data"
    && builtins.elem "bind" config.fileSystems."/public".options;
  pipewire =
    config.security.rtkit.enable
    && config.services.pipewire.enable
    && config.services.pipewire.alsa.support32Bit
    && config.services.pipewire.pulse.enable
    && !config.services.pipewire.jack.enable
    && !config.services.pulseaudio.enable;
  database =
    config.services.postgresql.enable
    && config.services.postgresql.dataDir == "/data/postgresql"
    && t.lib.versions.major config.services.postgresql.package.version == "19";
  metrics = config.services.prometheus.exporters.node.enable;
  downloads =
    config.services.qbittorrent.enable
    && config.services.qbittorrent.profileDir == "/data/qbittorrent"
    && config.services.qbittorrent.webuiPort == 8080;
  downloads-overridable =
    changed.services.qbittorrent.user == "downloads"
    && changed.services.qbittorrent.group == "downloads"
    && changed.services.qbittorrent.profileDir == "/srv/downloads"
    && changed.services.qbittorrent.webuiPort == 9090;
  resolver =
    let
      resolve = config.services.resolved.settings.Resolve;
      changedResolve = changed.services.resolved.settings.Resolve;
    in
    config.services.resolved.enable
    && resolve.DNSSEC == "false"
    && resolve.DNS == [ "127.0.0.1" ]
    && resolve.FallbackDNS == [ ]
    && resolve.Domains == [ "~." ]
    && resolve.DNSOverTLS == "false"
    && resolve.DNSStubListener == "no"
    && config.environment.etc."resolv.conf".source == "/run/systemd/resolve/resolv.conf"
    && changedResolve.DNS == [ "127.0.0.1" ]
    && changedResolve.FallbackDNS == [ "223.5.5.5" ]
    && changedResolve.Domains == [ "~example.test" ]
    && changedResolve.DNSOverTLS == "opportunistic"
    && changedResolve.DNSStubListener == "yes"
    && changed.environment.etc."resolv.conf".source == "/run/systemd/resolve/stub-resolv.conf";
  resolver-disabled-cleans-up =
    !resolverDisabled.services.resolved.enable
    && !(resolverDisabled.systemd.services ? systemd-resolved)
    && !(resolverDisabled.environment.etc ? "resolv.conf")
    && resolverDisabled.networking.nameservers == [ "127.0.0.1" ]
    && resolverDisabled.services.resolved.settings.Resolve.DNS == [ "192.0.2.53" ]
    && !(resolverDisabled.services.resolved.settings.Resolve ? FallbackDNS)
    && resolverDisabled.services.resolved.settings.Resolve.Domains == [ ];
  samba =
    config.services.samba.enable
    && !config.services.samba.nmbd.enable
    && !config.services.samba.winbindd.enable
    && config.services.samba.settings.global."server min protocol" == "SMB2";
  samba-client =
    !disabled.services.samba.enable
    && !(disabled.systemd.services ? samba-smbd)
    && disabled.boot.supportedFilesystems.cifs
    && disabled.environment.etc ? "samba/smb.conf"
    && disabled.security.wrappers."mount.cifs".setuid
    && disabled.services.samba.settings.global.workgroup == "WORKGROUP"
    && disabled.services.samba.settings.global."client min protocol" == "SMB2"
    && disabled.services.samba.settings.global."client max protocol" == "SMB3"
    && builtins.elem "d /run/lock/samba 0755 root root - -" disabled.systemd.tmpfiles.rules
    && !(builtins.elem "d /var/lock/samba 0755 root root - -" disabled.systemd.tmpfiles.rules)
    && t.hasPackages disabled.environment.systemPackages [
      "samba"
      "cifs-utils"
    ];
  samba-interface-overridable =
    changed.services.samba.settings.global.interfaces == "enp1s0"
    && changed.services.samba.settings.global.workgroup == "HOMELAB"
    && changed.services.samba.settings.global."client min protocol" == "SMB3";
  ssh-public-key-only =
    config.services.openssh.openFirewall
    && ssh.PubkeyAuthentication
    && ssh.AuthenticationMethods == "publickey"
    && !ssh.PasswordAuthentication
    && !ssh.KbdInteractiveAuthentication
    && ssh.PermitRootLogin == "no"
    && !ssh.X11Forwarding
    && ssh.MaxAuthTries == 3
    && ssh.MaxStartups == "10:30:30"
    && ssh.LogLevel == "VERBOSE";
  ssh-limits-overridable =
    changed.services.openssh.openFirewall
    && changed.services.openssh.settings.MaxAuthTries == 5
    && changed.services.openssh.settings.MaxStartups == "20:30:60"
    && changed.services.openssh.settings.LogLevel == "INFO";
  time-sync =
    !config.services.ntp.enable
    && config.services.timesyncd.enable
    &&
      config.services.timesyncd.servers == [
        "time.cloudflare.com"
        "nixos.pool.ntp.org"
        "cn.pool.ntp.org"
        "ntp.aliyun.com"
      ];
}
