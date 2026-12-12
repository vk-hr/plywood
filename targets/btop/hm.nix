{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.btop;
in
{
  options.programs.plywood.targets.btop.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.btop.enable;
    defaultText = lib.literalExpression "config.programs.btop.enable";
    description = "Theme btop. Reloads with `SIGUSR2` (btop >= 1.3.1).";
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "btop";
            output = "btop.theme";
          }
        ];
        programs.btop.settings.color_theme = "plywood";
        # btop only reads themes from its themes folders.
        xdg.configFile."btop/themes/plywood.theme".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/btop.theme";
        # Let a translucent terminal show through, as Stylix does.
        programs.btop.settings.theme_background = lib.mkIf (cfg.opacity.terminal != 1.0) (
          lib.mkDefault false
        );
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.btop.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
