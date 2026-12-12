{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  common = import ../../nix/common.nix { inherit lib pkgs; };
  # The theme for the pinned polarity, which changes only at rebuild.
  pinnedTheme = (common.resolve cfg).iconTheme;
in
{
  options.programs.plywood.targets.icons.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Install `icons` and select the theme for the polarity: GTK through
      `gtk.iconTheme` and a `gtk-icons` target that writes dconf's
      `icon-theme` on every polarity change, so running GTK apps follow
      previews; Qt through `qt6ct.conf` with the Qt target, at rebuild.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.icons.enable && cfg.icons != null) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "gtk-icons";
            output = "gtk-icons.txt";
          }
        ];
        programs.plywood.internal.recordOutputs = [ "gtk-icons.txt" ];
        home.packages = [ cfg.icons.package ];
        # Defaults, so Stylix's equal definitions take over when imported.
        gtk.enable = lib.mkDefault true;
        gtk.iconTheme = {
          package = lib.mkDefault cfg.icons.package;
          name = lib.mkDefault pinnedTheme;
        };
      }
      (lib.mkIf cfg.targets.qt.enable {
        qt.qt6ctSettings.Appearance.icon_theme = pinnedTheme;
      })
    ]
  );
}
