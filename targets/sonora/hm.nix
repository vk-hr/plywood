{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.sonora;
  # Sonora skips symlinks in its themes folder and watches the folder, so
  # the reload copies the rendered file in. The rename keeps it from
  # reading a half-written theme.
  install = pkgs.writeShellScript "plywood-sonora-theme" ''
    set -eu
    PATH=${lib.makeBinPath [ pkgs.coreutils ]}
    dir="${config.xdg.configHome}/sonora/themes"
    mkdir -p "$dir"
    tmp="$(mktemp "$dir/.plywood.XXXXXX")"
    trap 'rm -f -- "$tmp"' EXIT
    cp -- "$1" "$tmp"
    chmod 644 "$tmp"
    mv -f -- "$tmp" "$dir/plywood.json"
  '';
in
{
  options.programs.plywood.targets.sonora.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.sonora.enable or false;
    defaultText = lib.literalExpression "config.programs.sonora.enable";
    description = ''
      Theme Sonora with a theme named `plywood`. Copies the theme into
      Sonora's themes folder (the app ignores symlinks), which Sonora
      watches, and selects it through `programs.sonora.settings` as a
      default. Sonora merges those settings at every launch, so set
      `programs.sonora.settings.appearance.theme` to keep another theme.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "sonora";
            output = "sonora.json";
            reload = [
              install
              "${cfg.renderedDir}/sonora.json"
            ];
          }
        ];
        # The copy lives outside the rendered dir, so activation renders it
        # again in case the copy is gone.
        programs.plywood.internal.recordOutputs = [ "sonora.json" ];
      }

      (lib.optionalAttrs (options ? programs.sonora.settings) {
        programs.sonora.settings.appearance.theme = lib.mkDefault "plywood";
      })
    ]
  );
}
