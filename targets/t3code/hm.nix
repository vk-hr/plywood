{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.t3code;
  # T3 Code skips symlinks in its themes folder, so the reload copies the
  # rendered file. `t3 theme set` is what connected clients switch to.
  t3 = if pkgs ? t3code then lib.getExe' pkgs.t3code "t3" else "t3";
  install = pkgs.writeShellScript "plywood-t3-theme" ''
    install -Dm644 -- "$1" "$HOME/.t3/userdata/themes/plywood.json"
    "$2" theme set plywood >/dev/null || true
  '';
in
{
  options.programs.plywood.targets.t3code.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Theme T3 Code. Copies the theme into `~/.t3/userdata/themes` (the
      app ignores symlinks) and runs `t3 theme set plywood`, which
      connected clients follow. Opt in: the `t3` package is not in
      nixpkgs.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) {
    programs.plywood.internal.targets = [
      {
        name = "t3code";
        output = "t3.json";
        reload = [
          install
          "${cfg.renderedDir}/t3.json"
          t3
        ];
      }
    ];
  };
}
