{ pkgs, ... }:
{
  programs.niri.enable = true;
  xdg.portal.extraPortals = [ pkgs.niri-input-portal ];
}
