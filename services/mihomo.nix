#!#
# Copyright (c) 1970-2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: mihomo.nix
# Author: mingcheng <mingcheng@apache.org>
# File Created: 2026-11-10 16:20:00
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-11-10 18:31:51
##

{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.mihomo;
  adguard = config.services.adguardhome;
  timesyncd = config.services.timesyncd;
  configPath = toString cfg.configFile;
  mixedPort = toString cfg.localSettings.mixed-port;
  yamlFormat = pkgs.formats.yaml { };
  fallbackNameservers = [
    "223.5.5.5"
    "119.29.29.29"
  ];
  # TUN also intercepts bootstrap queries. Only the hostname, not the URL
  # (including any port or path), belongs in the fake-IP exceptions.
  upstreamHosts =
    let
      dns = adguard.settings.dns or { };
      host =
        upstream:
        let
          parts = builtins.match "(https|h3|tls|quic)://([a-zA-Z0-9.-]*[a-zA-Z])(:[0-9]+)?(/.*)?" upstream;
        in
        lib.optional (parts != null) (builtins.elemAt parts 1);
    in
    lib.optionals adguard.enable (
      lib.concatMap host ((dns.upstream_dns or [ ]) ++ (dns.fallback_dns or [ ]))
    );
  fallbackConfigFile = yamlFormat.generate "mihomo-fallback.yaml" {
    # Default to "rule" so configs with rules that omit `mode` behave as expected,
    # while missing/empty/broken configs still fall back to MATCH,DIRECT below.
    mode = "rule";
    rules = [ "MATCH,DIRECT" ];
    dns = {
      default-nameserver = fallbackNameservers;
      nameserver = fallbackNameservers;
    };
  };
  localConfigFile = yamlFormat.generate "mihomo-local.yaml" cfg.localSettings;
  proxyHost =
    if (cfg.localSettings.bind-address or "127.0.0.1") == "0.0.0.0" then
      "127.0.0.1"
    else
      cfg.localSettings.bind-address or "127.0.0.1";
  mergeConfigScript = pkgs.writeShellApplication {
    name = "mihomo-merge-config";
    runtimeInputs = [ pkgs.yq-go ];
    text = ''
      umask 0077
      # shellcheck disable=SC2016
      if ! yq eval-all '. as $item ireduce ({}; . * $item)' \
        "${fallbackConfigFile}" \
        "$CREDENTIALS_DIRECTORY/config.yaml" \
        "${localConfigFile}" \
        > "$RUNTIME_DIRECTORY/config.yaml.tmp"; then
        echo "Warning: failed to merge $CREDENTIALS_DIRECTORY/config.yaml, falling back to DIRECT mode" >&2
        # shellcheck disable=SC2016
        yq eval-all '. as $item ireduce ({}; . * $item)' \
          "${fallbackConfigFile}" \
          "${localConfigFile}" \
          > "$RUNTIME_DIRECTORY/config.yaml.tmp"
      fi
      mv "$RUNTIME_DIRECTORY/config.yaml.tmp" "$RUNTIME_DIRECTORY/config.yaml"
    '';
  };
in
{
  options.services.mihomo.localSettings = lib.mkOption {
    type = yamlFormat.type;
    default = { };
    description = ''
      Non-secret local settings merged on top of {option}`services.mihomo.configFile`
      at service startup so host-specific ports, bind address, DNS, and TUN settings
      remain consistent with local system configuration. These settings go into the
      Nix store; keep subscriptions and credentials in the runtime source file.
    '';
  };

  config = {
    networking.proxy = lib.mkIf cfg.enable {
      default = lib.mkDefault "http://${proxyHost}:${mixedPort}";
      noProxy = lib.mkDefault "127.0.0.1,localhost,internal.domain";
    };

    services.mihomo = {
      enable = lib.mkDefault true;
      configFile = lib.mkDefault "/etc/mihomo.yaml";
      tunMode = lib.mkDefault true;
      webui = lib.mkDefault pkgs.metacubexd;
      localSettings = {
        mixed-port = lib.mkDefault 7890;
        bind-address = lib.mkDefault "127.0.0.1";
        allow-lan = lib.mkDefault false;
        external-controller = lib.mkIf (cfg.webui != null) (lib.mkDefault "127.0.0.1:9090");
        log-level = lib.mkDefault "info";
        dns = {
          enable = lib.mkDefault true;
          listen = lib.mkDefault "127.0.0.1:1053";
          enhanced-mode = lib.mkDefault "fake-ip";
          fake-ip-range = lib.mkDefault "198.18.0.1/16";
          fake-ip-filter-mode = lib.mkDefault "blacklist";
          fake-ip-filter = lib.mkDefault (
            lib.unique (
              upstreamHosts
              ++ lib.optionals timesyncd.enable (lib.defaultTo [ ] timesyncd.servers)
              ++ [
                "*.lan"
                "*.local"
                "*.localhost"
                "+.home.arpa"
                "localhost.ptlogin2.qq.com"
                "+.ntp.org"
                "ntp.*"
                "time.*"
                "time.*.com"
                "time.*.gov"
                "time.*.edu.cn"
                "+.alidns.com"
                "+.doh.pub"
                "connectivitycheck.gstatic.com"
                "detectportal.firefox.com"
                "captive.apple.com"
                "nmcheck.gnome.org"
                "networkcheck.kde.org"
              ]
            )
          );
        };
        sniffer = lib.mkIf cfg.tunMode {
          enable = lib.mkDefault true;
          sniff = {
            HTTP = {
              ports = lib.mkDefault [
                80
                "8080-8880"
              ];
              override-destination = lib.mkDefault true;
            };
            TLS = {
              ports = lib.mkDefault [
                443
                8443
              ];
            };
            QUIC = {
              ports = lib.mkDefault [
                443
                8443
              ];
            };
          };
        };
        tun = {
          # An imported profile must not enable TUN without CAP_NET_ADMIN.
          enable = lib.mkDefault cfg.tunMode;
        }
        // lib.optionalAttrs cfg.tunMode {
          # Use userspace gvisor stack so TUN TCP connections do not re-enter the
          # kernel INPUT chain and get dropped by system/security.nix's firewall.
          stack = lib.mkDefault "gvisor";
          auto-route = lib.mkDefault true;
          auto-detect-interface = lib.mkDefault true;
          dns-hijack = lib.mkDefault [
            "any:53"
            "tcp://any:53"
          ];
        };
      };
    };

    systemd = lib.mkIf cfg.enable {
      services.mihomo = {
        wants = [ "mihomo-ensure-config.service" ];
        after = [
          "mihomo-ensure-config.service"
        ]
        ++ lib.optional adguard.enable "adguardhome.service";
        restartTriggers = [
          fallbackConfigFile
          localConfigFile
        ];
        serviceConfig = {
          RuntimeDirectory = "mihomo";
          RuntimeDirectoryMode = "0700";
          Restart = lib.mkDefault "on-failure";
          RestartSec = lib.mkDefault "5s";
          RestartSteps = lib.mkDefault 4;
          RestartMaxDelaySec = lib.mkDefault "1min";
          # A lost default route can generate thousands of repeated TUN warnings.
          LogRateLimitIntervalSec = lib.mkDefault "30s";
          LogRateLimitBurst = lib.mkDefault 300;
          ExecStartPre = lib.getExe mergeConfigScript;
          ExecStart = lib.mkForce (
            lib.concatStringsSep " " (
              [
                (lib.getExe cfg.package)
                "-d /var/lib/private/mihomo"
                "-f \${RUNTIME_DIRECTORY}/config.yaml"
              ]
              ++ lib.optional (cfg.webui != null) "-ext-ui ${cfg.webui}"
              ++ lib.optional (cfg.extraOpts != null) cfg.extraOpts
            )
          );
        };
      };

      services.mihomo-ensure-config = {
        description = "Ensure Mihomo configuration file exists";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${config.systemd.package}/bin/systemd-tmpfiles --create mihomo.conf";
        };
      };

      services.mihomo-reload = {
        description = "Reload Mihomo when configuration file changes";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${config.systemd.package}/bin/systemctl try-restart mihomo.service";
        };
      };

      paths.mihomo = {
        description = "Watch Mihomo configuration file for changes";
        wantedBy = [ "multi-user.target" ];
        pathConfig = {
          PathChanged = configPath;
          Unit = "mihomo-reload.service";
        };
      };

      tmpfiles.settings.mihomo.${configPath}.f = {
        mode = "0600";
        argument = lib.mkDefault ''
          mixed-port: ${mixedPort}
          bind-address: 127.0.0.1
          allow-lan: false
          mode: direct
          log-level: info
          rules:
            - MATCH,DIRECT
        '';
      };
    };
  };
}
