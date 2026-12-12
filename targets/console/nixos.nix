# The console cannot preview. It follows the pinned palette at rebuild.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  common = import ../../nix/common.nix { inherit lib pkgs; };
  # Same order as Stylix's console target. Values are bare hex. Without a
  # pin, this is the declared scheme.
  palette = lib.mapAttrs (_: hex: lib.removePrefix "#" hex) (common.resolve cfg).palette;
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
