# File: networking.nix
# Author: Ming Cheng<mingcheng@outlook.com>
#
# Created Date: Thursday, August 18th 2022, 11:09:16 am
# Last Modified: Thursday, August 18th 2022, 11:14:57 am
#
# http://www.opensource.org/licenses/MIT

{ config, lib, ... }:
{
  networking = {
    enableIPv6 = lib.mkDefault false;
    useDHCP = lib.mkDefault true;
  };

  boot.kernelParams = lib.mkIf (!config.networking.enableIPv6) [ "ipv6.disable=1" ];
}
