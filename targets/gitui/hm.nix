{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.gitui;
in
{
  options.programs.plywood.targets.gitui.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.gitui.enable;
    defaultText = lib.literalExpression "config.programs.gitui.enable";
    description = ''
      Theme gitui. Its `theme.ron` links to the rendered theme, so
      `programs.gitui.theme` is ignored. gitui reads it at startup.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "gitui";
            output = "gitui.ron";
          }
        ];
        xdg.configFile."gitui/theme.ron".source = lib.mkForce (
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/gitui.ron"
        );
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.gitui.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
