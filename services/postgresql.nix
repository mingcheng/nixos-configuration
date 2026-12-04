#!#
# Copyright (c) 1970-2026 mingcheng, all rights reserved.
#
# This source code is licensed under the MIT License,
# which is located in the LICENSE file in the source tree's root directory.
#
# File: postgresql.nix
# Author: mingcheng <mingcheng@apache.org>
# Created Date: Wednesday, August 17th 2022, 9:52:10 am
#
# Modified By: mingcheng <mingcheng@apache.org>
# Last Modified: 2026-12-04 00:11:06
##

{ pkgs, ... }:
{
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_19;
    dataDir = "/data/postgresql";
  };
}
