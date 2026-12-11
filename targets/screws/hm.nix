{ config, lib, ... }:
let
  cfg = config.programs.plywood;
  target = cfg.targets.screws;
in
{
  options.programs.plywood.targets.screws.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.screws.enable or false;
    defaultText = lib.literalExpression "config.programs.screws.enable";
    description = ''
      Render the theme on screen for Screws (`${cfg.renderedDir}/screws.json`)
      and run `screws ctl theme reload`.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) {
    programs.plywood.internal.targets = [
      {
        name = "screws";
        output = "screws.json";
      }
    ];
  };
}
