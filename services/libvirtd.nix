# File: libvirtd.nix
# Author: Ming Cheng<mingcheng@outlook.com>
#
# Created Date: Sunday, August 14th 2022, 9:45:39 pm
# Last Modified: Monday, August 15th 2022, 10:37:10 pm
#
# http://www.opensource.org/licenses/MIT

{ config, lib, ... }:
let
  cfg = config.virtualisation.libvirtd;
in
{
  environment.variables = lib.mkIf cfg.enable {
    LIBVIRT_DEFAULT_URI = lib.mkDefault "qemu:///system";
  };

  security.polkit.enable = lib.mkIf cfg.enable (lib.mkDefault true);

  virtualisation.libvirtd = {
    enable = lib.mkDefault true;
    qemu = {
      runAsRoot = lib.mkDefault false;
    };
    onShutdown = lib.mkDefault "shutdown";
    allowedBridges = lib.mkDefault [
      "br0"
      "virbr0"
    ];
  };
}
