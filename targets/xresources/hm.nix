{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  # Wayland sessions without Xwayland have no display to merge into.
  merge = pkgs.writeShellScript "plywood-xrdb-merge" ''
    [ -n "''${DISPLAY-}" ] || exit 0
    exec ${lib.getExe pkgs.xrdb} -merge ${lib.escapeShellArg "${cfg.renderedDir}/xresources"}
  '';
in
{
  options.programs.plywood.targets.xresources.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Theme `~/.Xresources` colors and merge them into the running
      database with `xrdb -merge`. The cursor theme and size come from
      the cursor target (`home.pointerCursor.x11`). On by default, as in
      Stylix. Without `DISPLAY`, the merge is skipped.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.xresources.enable) {
    programs.plywood.internal.targets = [
      {
        name = "xresources";
        output = "xresources";
        reload = [ "${merge}" ];
      }
    ];
    xresources.extraConfig = ''
      #include "${cfg.renderedDir}/xresources"
    '';
  };
}
