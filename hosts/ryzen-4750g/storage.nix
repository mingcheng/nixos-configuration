#!#
# Copyright (c) 2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: storage.nix
# Author: mingcheng <mingcheng@apache.org>
# File Created: 2026-11-16 21:50:58
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-12-25
##

{
  config,
  lib,
  ...
}:
let
  backupMount = "/mnt/backup";
in
{
  fileSystems.${backupMount} = {
    # Whole-disk btrfs on the backup HDD. `nofail` keeps boot working if absent.
    device = lib.mkDefault "/dev/disk/by-label/backup";
    fsType = "btrfs";
    options = [
      "noatime"
      "compress=zstd:3"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  services.smartd = {
    enable = lib.mkDefault true;
    defaults.monitored = lib.mkDefault "-a -n standby,q -W 5,65,75 -s (S/../.././02|L/../../7/04)";
    extraOptions = lib.mkDefault [ "--savestates=/var/lib/smartd/" ];
  };

  # Scrub the backup disk to detect silent corruption.
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ backupMount ];
  };

  systemd.services = lib.optionalAttrs config.services.smartd.enable {
    smartd.serviceConfig = {
      StateDirectory = "smartd";
      StateDirectoryMode = "0700";
    };
  };
}
