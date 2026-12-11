{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.opencode;
  opencode = config.programs.opencode;
in
{
  options.programs.plywood.targets.opencode.enable = lib.mkOption {
    type = lib.types.bool;
    default = (config.programs.opencode or { enable = false; }).enable;
    defaultText = lib.literalExpression "config.programs.opencode.enable";
    description = ''
      Theme OpenCode 2 with a theme named `plywood`. Running TUIs rescan
      themes on `SIGUSR2`. With `programs.opencode.mutableSettings`, the
      Home Manager CLI layer selects it; otherwise select it once in the
      TUI settings, which OpenCode keeps in its own `cli.json`.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "opencode";
            output = "opencode.json";
          }
        ];
        xdg.configFile."opencode/themes/plywood.json".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/opencode.json";
        # The layer goes through an environment variable and leaves the
        # app-owned `cli.json` alone. Without it, a `cli` value would make
        # Home Manager own `cli.json`.
        programs.opencode.cli = lib.mkIf opencode.mutableSettings {
          theme.name = lib.mkDefault "plywood";
        };
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.opencode.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
