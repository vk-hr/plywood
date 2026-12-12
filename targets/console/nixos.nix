# The console cannot preview. It follows the pinned palette at rebuild.
{ config, lib, ... }:
let
  cfg = config.programs.plywood;
  palette = lib.mapAttrs (_: lib.removePrefix "#") config.lib.plywood.palette;
  # Same order as Stylix's console target.
  colors = [
    palette.base00
    palette.base08
    palette.base0B
    palette.base0A
    palette.base0D
    palette.base0E
    palette.base0C
    palette.base05
    palette.base03
    palette.base08
    palette.base0B
    palette.base0A
    palette.base0D
    palette.base0E
    palette.base0C
    palette.base07
  ];
in
{
  # A default, so an explicit `console.colors` wins. Disable Stylix's
  # console target or its normal-priority value wins instead.
  config = lib.mkIf cfg.enable {
    console.colors = lib.mkDefault colors;
  };
}
