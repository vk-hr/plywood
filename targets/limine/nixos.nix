# Limine cannot preview. It follows the pinned palette at rebuild.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  common = import ../../nix/common.nix { inherit lib pkgs; };
  # Bare hex. Without a pin, this is the declared scheme, as for the console.
  palette = lib.mapAttrs (_: hex: lib.removePrefix "#" hex) (common.resolve cfg).palette;
  # Same slots as Stylix's Limine target. Values are bare hex.
  term =
    p:
    lib.concatMapStringsSep ";" (key: p.${key}) [
      "base05"
      "base08"
      "base0B"
      "base0A"
      "base0D"
      "base0E"
      "base0C"
      "base00"
    ];
  bright =
    p:
    lib.concatMapStringsSep ";" (key: p.${key}) [
      "base00"
      "base08"
      "base0B"
      "base0A"
      "base0D"
      "base0E"
      "base0C"
      "base05"
    ];
  bare = color: lib.removePrefix "#" color;
in
{
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        # Defaults, so an explicit setting in the user's config wins.
        # Branding and help match the laptop's current colors: green, and
        # yellow for the bright help digit.
        boot.loader.limine.style = {
          backdrop = lib.mkDefault palette.base00;
          graphicalTerminal = {
            palette = lib.mkDefault (term palette);
            brightPalette = lib.mkDefault (bright palette);
            background = lib.mkDefault palette.base00;
            foreground = lib.mkDefault palette.base05;
            brightBackground = lib.mkDefault palette.base05;
            brightForeground = lib.mkDefault palette.base0A;
          };
          interface = {
            brandingColor = lib.mkDefault (bare config.lib.plywood.semantic.hues.green);
            helpColor = lib.mkDefault (bare config.lib.plywood.semantic.hues.green);
            helpColorBright = lib.mkDefault (bare config.lib.plywood.semantic.hues.yellow);
          };
        };
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.limine.enable = false; }
      ))
    ]
  );
}
