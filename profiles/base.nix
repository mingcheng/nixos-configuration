#!#
# Copyright (c) 1970-2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: base.nix
# Author: mingcheng <mingcheng@apache.org>
# File Created: 1970-01-01 08:00:00
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-11-05 14:16:55
##

{ config, lib, ... }:
{
  imports = [
    ../system/nixconfig.nix
    ../system/networking.nix
    ../system/mainland.nix
    ../system/i18n.nix
    ../system/sudo.nix
  ];

  # Bound persistent systemd journal growth across long-running hosts and VMs.
  services.journald.settings.Journal = {
    SystemMaxUse = lib.mkDefault "500M";
    MaxRetentionSec = lib.mkDefault "1month";
  };

  # resolvconf restarts nscd whenever resolv.conf is regenerated to flush its
  # cache. nsncd keeps no cache, so the restart would only interrupt NSS lookups.
  networking.resolvconf.extraConfig = lib.optionalString (
    config.services.nscd.enable && config.services.nscd.enableNsncd
  ) "libc_restart=':'";
}
