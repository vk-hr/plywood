{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.prismlauncher;
  fonts = config.lib.plywood.fonts;
  theme = config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/prismlauncher.json";
in
{
  options.programs.plywood.targets.prismlauncher.enable = lib.mkOption {
    type = lib.types.bool;
    default = (config.programs.prismlauncher or { enable = false; }).enable;
    defaultText = lib.literalExpression "config.programs.prismlauncher.enable";
    description = ''
      Install a Prism Launcher theme named `plywood` and select it. Widget
      and console colors follow the rendered theme, which Prism reads at
      startup. The console font comes from `fonts.monospace` when that role
      is set. Configures `programs.prismlauncher`; set its `package = null`
      when Prism comes from elsewhere.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "prismlauncher";
            output = "prismlauncher.json";
          }
        ];
        warnings = lib.optional (!(config.programs.prismlauncher or { enable = false; }).enable) ''
          programs.plywood.targets.prismlauncher is on, but
          programs.prismlauncher is off, so Prism does not select the
          theme. Enable programs.prismlauncher (with `package = null` if
          Prism comes from elsewhere).
        '';
        programs.prismlauncher.settings = {
          ApplicationTheme = "plywood";
        }
        // lib.optionalAttrs (fonts ? monospace) {
          ConsoleFont = fonts.monospace.name;
          ConsoleFontSize = fonts.sizes.terminal;
        };
        xdg.dataFile."PrismLauncher/themes/plywood/theme.json".source = theme;
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.prismlauncher.enable = lib.mkDefault false; }
      ))
    ]
  );
}
