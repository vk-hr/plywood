{ config, lib, ... }:
let
  cfg = config.programs.plywood;
in
{
  options.programs.plywood.targets.xresources.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Theme `~/.Xresources` colors and merge them into the running
      database with `xrdb -merge`. The cursor theme and size come from
      the cursor target (`home.pointerCursor.x11`). Opt in: an X
      session is not the default.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.xresources.enable) {
    programs.plywood.internal.targets = [
      {
        name = "xresources";
        output = "xresources";
        reload = [
          "xrdb"
          "-merge"
          "${cfg.renderedDir}/xresources"
        ];
      }
    ];
    xresources.extraConfig = ''
      #include "${cfg.renderedDir}/xresources"
    '';
  };
}
