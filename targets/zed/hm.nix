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
  # `mkIf` still reads the keys of an attrset it guards, so this must not
  # touch `config.lib.plywood` when Plywood is off.
  pinned = if cfg.enable then config.lib.plywood.fonts else { };
  # Zed sizes are pixels; Stylix's points convert at 4/3.
  pixels = points: points * 4.0 / 3.0;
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
        programs.zed-editor.userSettings = {
          theme = lib.mkDefault "Plywood";
          # Static: Zed reads fonts from settings.json, which Plywood does
          # not edit. Defaults, so Stylix's equal values and the user's win.
          buffer_font_size = lib.mkDefault (pixels cfg.fonts.sizes.terminal);
          ui_font_size = lib.mkDefault (pixels cfg.fonts.sizes.applications);
        }
        // lib.optionalAttrs (pinned ? monospace) {
          buffer_font_family = lib.mkDefault pinned.monospace.name;
        }
        // lib.optionalAttrs (pinned ? sansSerif) {
          ui_font_family = lib.mkDefault pinned.sansSerif.name;
        };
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
