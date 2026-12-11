{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.fzf;
in
{
  options.programs.plywood.targets.fzf.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.fzf.enable;
    defaultText = lib.literalExpression "config.programs.fzf.enable";
    description = ''
      Theme fzf through `FZF_DEFAULT_OPTS_FILE` (fzf >= 0.47), which every
      run reads. Colors in `FZF_DEFAULT_OPTS`, such as
      `programs.fzf.colors`, still win.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "fzf";
            output = "fzf.opts";
          }
        ];
        home.sessionVariables.FZF_DEFAULT_OPTS_FILE = "${cfg.renderedDir}/fzf.opts";
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.fzf.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
