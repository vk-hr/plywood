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
  pinned = (common.resolve cfg).pinned;
  # Same order as Stylix's console target. Values are bare hex.
  palette = pinned.palette or null;
  colors =
    if palette == null then
      null
    else
      [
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
  # A default, so Stylix's own console target wins while it is imported.
  # After Stylix is removed, this is the palette.
  config = lib.mkIf (cfg.enable && colors != null) {
    console.colors = lib.mkDefault colors;
  };
}
