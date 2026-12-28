#!#
# Copyright (c) 1970-2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: tuning.nix
# Author: mingcheng <mingcheng@apache.org>
# File Created: 1970-01-01 08:00:00
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-12-27 20:11:19
##

{ lib, ... }:
{
  imports = [
    ../../system/zram.nix
  ];

  # Disable ipv6 on this machine.
  networking.enableIPv6 = lib.mkForce false;

  # X1 Carbon Gen 8: i7-10510U (4C/8T, 15 W), 16 GiB RAM, WD SN750 NVMe
  # with F2FS root, UHD GT2, AX201 CNVi Wi-Fi 6, JHL6540 TB3, cAVS/SOF.
  # PPD already controls intel_pstate/HWP and ThinkPad platform_profile.
  # Do not add TLP/tuned or force a governor/EPP that competes with Plasma.
  # Thermald exits on this machine because thinkpad_acpi/dytc_lapmode is
  # present; respect its compatibility check instead of forcing it to run.
  services.thermald.enable = lib.mkForce false;

  # Disable the fingerprint reader on this machine.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="06cb", ATTR{idProduct}=="00bd", ATTR{authorized}="0"
  '';

  # Disable thermald as it conflicts with thinkpad_acpi/dytc_lapmode.
  # The following udev rule disables the problematic USB device on this machine.
  # This rule targets the USB device with vendor ID 06cb and product ID 00bd, marking it as unauthorized.
  #
  # systemd.paths.x1-isolate-usb2-port = {
  #   wantedBy = [ "multi-user.target" ];
  #   pathConfig.PathExistsGlob = "/sys/class/typec/port0/usb*-port2/disable";
  # };
  # systemd.services.x1-isolate-usb2-port = {
  #   description = "Isolate the unstable USB 2.0 branch of X1 Type-C port0";
  #   serviceConfig = {
  #     Type = "oneshot";
  #     RemainAfterExit = true;
  #   };
  #   script = ''
  #     for port in /sys/class/typec/port0/usb*-port2; do
  #       target=$(readlink -f "$port") || continue
  #       case "$target" in
  #         /sys/devices/pci0000:00/0000:00:14.0/usb*/*-0:1.0/usb*-port2)
  #           if [[ $(<"$target/../../idProduct") == 0002 && $(<"$target/location") == 0x80000003 ]]; then
  #             echo 1 > "$target/disable"
  #             exit 0
  #           fi
  #           ;;
  #       esac
  #     done
  #     echo 'X1 USB 2.0 port identity did not match; no port disabled' >&2
  #     exit 1
  #   '';
  # };

  # About 4 GiB logical compressed swap, allocated on demand, ahead of NVMe.
  # Keep the existing 16.9 GiB disk swap and boot.resumeDevice for hibernation.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 25;
    priority = 100;
  };

  # zram is RAM-backed and outranks the NVMe swap, so let anonymous pages go
  # there first instead of reclaiming F2FS file pages, and disable the 8-page
  # swap readahead that only wastes decompression work. Smaller dirty ratios
  # keep SN750 writeback smooth instead of stalling on ~3 GiB of dirty pages.
  boot.kernel.sysctl = {
    "vm.swappiness" = 100;
    "vm.page-cluster" = 0;
    "vm.dirty_ratio" = 10;
    "vm.dirty_background_ratio" = 5;
  };

  # Bound local build pressure on a 15 W CPU / 16 GiB desktop. These are
  # scheduling hints, not hard CPU or memory limits; retain binary substitutes.
  nix.settings = {
    max-jobs = lib.mkDefault 2;
    cores = lib.mkDefault 4;
  };
}
