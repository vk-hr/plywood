# Limine cannot preview. It follows the pinned palette at rebuild.
{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  bare = lib.removePrefix "#";
  palette = lib.mapAttrs (_: bare) config.lib.plywood.palette;
  inherit (config.lib.plywood.semantic) hues;
  # Same slots as Stylix's Limine target.
  colors = keys: lib.concatMapStringsSep ";" (key: palette.${key}) keys;
in
{
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        # Defaults, so an explicit setting in the user's config wins.
        boot.loader.limine.style = {
          backdrop = lib.mkDefault palette.base00;
          graphicalTerminal = {
            palette = lib.mkDefault (colors [
              "base05"
              "base08"
              "base0B"
              "base0A"
              "base0D"
              "base0E"
              "base0C"
              "base00"
            ]);
            brightPalette = lib.mkDefault (colors [
              "base00"
              "base08"
              "base0B"
              "base0A"
              "base0D"
              "base0E"
              "base0C"
              "base05"
            ]);
            background = lib.mkDefault palette.base00;
            foreground = lib.mkDefault palette.base05;
            brightBackground = lib.mkDefault palette.base05;
            brightForeground = lib.mkDefault palette.base0A;
          };
          interface = {
            brandingColor = lib.mkDefault (bare hues.green);
            helpColor = lib.mkDefault (bare hues.green);
            helpColorBright = lib.mkDefault (bare hues.yellow);
          };
        };
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.limine.enable = lib.mkDefault false; }
      ))
    ]
  );
}
