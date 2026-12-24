#!#
# Copyright (c) 2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: apcupsd.nix
# Author: mingcheng <mingcheng@apache.org>
# Created Date: Sunday, August 14th 2022, 9:45:39 pm
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-12-10 23:12:54
##

{ config, lib, ... }:
{
  services.apcupsd = {
    enable = lib.mkDefault true;
    configText = lib.mkDefault ''
      UPSCABLE usb
      UPSTYPE usb
      DEVICE
      UPSCLASS standalone
      UPSMODE disable

      ONBATTERYDELAY 15
      BATTERYLEVEL 30
      MINUTES 5
      TIMEOUT 0
      NOLOGON disable

      NETSERVER on
      NISIP 127.0.0.1
      NISPORT 3551
    '';
  };

  systemd.services.apcupsd = lib.mkIf config.services.apcupsd.enable {
    serviceConfig = {
      Restart = lib.mkDefault "on-failure";
      RestartSec = lib.mkDefault "10s";
    };
  };
}
