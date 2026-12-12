{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  # `mkIf` still reads the keys of an attrset it guards, so this must not
  # touch `config.lib.plywood` when Plywood is off.
  pinned = if cfg.enable then removeAttrs config.lib.plywood.fonts [ "sizes" ] else { };
in
{
  options.programs.plywood.targets.fontconfig.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Install the pinned fonts system-wide, for system targets such as the
      console and the greeter, and make them the fontconfig defaults for
      `monospace`, `sans-serif`, `serif`, and `emoji`. Turns off Stylix's
      fontconfig target when all four are declared. Changes only at
      rebuild.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.fontconfig.enable) (
    lib.mkMerge [
      {
        fonts.packages = map (font: font.package) (lib.attrValues pinned);
        fonts.fontconfig.defaultFonts = lib.mapAttrs (_: font: [ font.name ]) pinned;
      }

      # Stylix would add only the same names, unless a family is left to it.
      (lib.optionalAttrs (options ? stylix.targets.fontconfig) (
        lib.mkIf (lib.length (lib.attrNames pinned) == 4) {
          stylix.targets.fontconfig.enable = lib.mkDefault false;
        }
      ))
    ]
  );
}
