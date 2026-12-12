{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.spicetify;
  # `spicetify apply` injects the theme and restarts Spotify. That is the
  # reload. There is no lighter one.
  apply = pkgs.writeShellScript "plywood-spicetify" ''
    set -eu
    if ! command -v spicetify >/dev/null 2>&1; then
      exit 0
    fi
    dest="$(spicetify config-dir)/Themes/plywood"
    mkdir -p "$dest"
    cp -- "$1" "$dest/color.ini"
    spicetify config current_theme plywood color_scheme base >/dev/null
    spicetify apply
  '';
in
{
  options.programs.plywood.targets.spicetify.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.spicetify.enable or false;
    defaultText = lib.literalExpression "config.programs.spicetify.enable";
    description = ''
      Theme Spicetify with a scheme named `base`. The reload copies the
      rendered `color.ini` into Spicetify's themes folder, selects it, and
      runs `spicetify apply`, which restarts Spotify.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "spicetify";
            output = "spicetify.ini";
            reload = [
              apply
              "${cfg.renderedDir}/spicetify.ini"
            ];
          }
        ];
      }

      (lib.optionalAttrs (options ? stylix.targets.spicetify) (
        lib.mkIf cfg.stylix.enable { stylix.targets.spicetify.enable = lib.mkDefault false; }
      ))
    ]
  );
}
