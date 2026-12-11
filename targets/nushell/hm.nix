{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.nushell;
in
{
  options.programs.plywood.targets.nushell.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.nushell.enable;
    defaultText = lib.literalExpression "config.programs.nushell.enable";
    description = ''
      Theme Nushell's `color_config`. A `pre_prompt` hook loads the colors
      on screen, so every shell follows a preview at its next prompt.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "nushell";
            output = "nushell.json";
          }
        ];
        programs.nushell.extraConfig = ''
          # Plywood: load the colors on screen before each prompt.
          $env.config.hooks.pre_prompt = (
            $env.config.hooks.pre_prompt? | default [] | append {||
              let file = "${cfg.renderedDir}/nushell.json"
              if ($file | path exists) {
                $env.config.color_config = (open $file)
              }
            }
          )
        '';
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.nushell.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
