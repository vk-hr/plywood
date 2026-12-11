{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.bat;
  bat = config.programs.bat;
  package = if bat.enable && bat.package != null then bat.package else pkgs.bat;
in
{
  options.programs.plywood.targets.bat.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.bat.enable;
    defaultText = lib.literalExpression "config.programs.bat.enable";
    description = ''
      Theme bat with a theme named `plywood`. A preview rebuilds bat's theme
      cache, so the next run uses it.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "bat";
            output = "bat.tmTheme";
            reload = [
              (lib.getExe package)
              "cache"
              "--build"
            ];
          }
        ];
        # bat builds its cache from its themes folder.
        xdg.configFile."bat/themes/plywood.tmTheme".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/bat.tmTheme";
        programs.bat.config.theme = lib.mkIf bat.enable (lib.mkDefault "plywood");
        # Without `programs.bat`, the variable selects the theme.
        home.sessionVariables.BAT_THEME = lib.mkIf (!bat.enable) (lib.mkDefault "plywood");
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.bat.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
