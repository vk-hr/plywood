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
  hasSpicetify = options.programs ? spicetify;
  # Do not call `common.resolve` here. Reading `cfg.stateFile` from this
  # module's config recurses through the NixOS shared settings.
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
  # A constant. Do not default this to `config.programs.spicetify.enable`:
  # that read recurses once this module also defines Spicetify settings.
  options.programs.plywood.targets.spicetify.enable = lib.mkOption {
    type = lib.types.bool;
    default = hasSpicetify;
    defaultText = lib.literalExpression "true when programs.spicetify exists";
    description = ''
      Theme Spicetify with a scheme named `base`. The reload copies the
      rendered `color.ini` into Spicetify's themes folder, selects it, and
      runs `spicetify apply`, which restarts Spotify. Needs the
      spicetify-nix module. On when that module is imported.
    '';
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && target.enable) {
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
    })

    (lib.optionalAttrs (options ? stylix && hasSpicetify) (
      lib.mkIf (cfg.enable && target.enable && cfg.stylix.enable) {
        stylix.targets.spicetify.enable = lib.mkDefault false;
      }
    ))
  ];
}
