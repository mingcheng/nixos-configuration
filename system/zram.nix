#!#
# Copyright (c) 1970-2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: zram.nix
# Author: mingcheng <mingcheng@apache.org>
# File Created: 2026-12-03 16:35:00
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-12-03 16:35:00
##

# Zram compressed RAM swap and VM writeback tuning. Defaults allocate 25% of
# RAM with zstd ahead of any disk swap; hosts can override memoryPercent.
{ lib, ... }:
{
  zramSwap = {
    enable = lib.mkDefault true;
    algorithm = lib.mkDefault "zstd";
    memoryPercent = lib.mkDefault 25;
    priority = lib.mkDefault 100;
  };

  # Prefer swapping cold anonymous pages into zram before reclaiming file cache,
  # disable multi-page swap readahead on zram, and bound dirty writeback spikes.
  boot.kernel.sysctl = {
    "vm.swappiness" = lib.mkDefault 100;
    "vm.page-cluster" = lib.mkDefault 0;
    "vm.dirty_ratio" = lib.mkDefault 10;
    "vm.dirty_background_ratio" = lib.mkDefault 5;
  };
}
