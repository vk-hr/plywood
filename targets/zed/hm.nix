{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.zed;
  zedTheme = "${config.xdg.configHome}/zed/themes/plywood.json";
in
{
  options.programs.plywood.targets.zed.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.zed-editor.enable or false;
    defaultText = lib.literalExpression "config.programs.zed-editor.enable";
    description = "Theme Zed with a live-reloading theme named Plywood.";
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "zed";
            output = "zed.json";
            # Zed watches its themes folder, not the file the link points to.
            # Touching the link itself is an event there.
            reload = [
              "touch"
              "-h"
              zedTheme
            ];
          }
        ];
        # A default, so a theme the user sets wins without a conflict.
        programs.zed-editor.userSettings.theme = lib.mkDefault "Plywood";
        xdg.configFile."zed/themes/plywood.json".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/zed.json";
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable {
          stylix.targets.zed.colors.enable = lib.mkDefault false;
        }
      ))
    ]
  );
}
