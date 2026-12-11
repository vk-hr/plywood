{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.kitty;
  kittyFont = target.enable && cfg.fonts.monospace != null;
in
{
  options.programs.plywood.targets.kitty.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.kitty.enable;
    defaultText = lib.literalExpression "config.programs.kitty.enable";
    description = "Theme kitty. kitty >= 0.47.1 reloads the include on its own.";
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "kitty";
            output = "kitty.conf";
          }
        ]
        ++ lib.optional kittyFont {
          name = "kitty-font";
          output = "kitty-font.conf";
        };

        # After Stylix's `font_family`, so the previewed font wins. Stylix
        # keeps the size.
        programs.kitty.extraConfig = lib.mkAfter (
          "include ${cfg.renderedDir}/kitty.conf\n"
          + lib.optionalString kittyFont "include ${cfg.renderedDir}/kitty-font.conf\n"
        );

        # Static, like opacity: previews keep the sizes.
        programs.kitty.settings.font_size = lib.mkDefault (toString cfg.fonts.sizes.terminal);

        # Static. Stylix's equal definition wins when imported.
        programs.kitty.settings.background_opacity = lib.mkIf (cfg.opacity.terminal != 1.0) (
          lib.mkDefault (toString cfg.opacity.terminal)
        );
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.kitty.colors.enable = false; }
      ))
    ]
  );
}
