{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.gtk;
  gtkImport = ''@import url("${cfg.renderedDir}/gtk.css");'';

  # Flatpak apps cannot follow links into the store, so activation copies
  # this theme to ~/.themes/plywood as real files. It is the base theme
  # with Plywood's rendered CSS imported at the end of each stylesheet.
  flatpakThemeDir = "${config.home.homeDirectory}/.themes/plywood";
  baseTheme =
    if config.gtk.theme != null then
      config.gtk.theme
    else
      {
        package = pkgs.adw-gtk3;
        name = "adw-gtk3";
      };
  flatpakTheme = pkgs.runCommandLocal "plywood-gtk-theme" { } ''
    cp -rL --no-preserve=mode ${baseTheme.package}/share/themes/${baseTheme.name} $out
    for css in $out/gtk-3.0/gtk.css $out/gtk-3.0/gtk-dark.css $out/gtk-4.0/gtk.css $out/gtk-4.0/gtk-dark.css; do
      if [ -f "$css" ]; then
        printf '\n%s\n' ${lib.escapeShellArg ''@import url("file://${cfg.renderedDir}/gtk.css");''} >>"$css"
      fi
    done
  '';
  installFlatpakTheme = pkgs.writeShellApplication {
    name = "plywood-install-flatpak-theme";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.diffutils
    ];
    text = ''
      src=$1
      dest=$2
      # A link would point outside the sandbox, so replace it even if it
      # resolves to the same files.
      if [ ! -L "$dest" ] && diff -rq -- "$src" "$dest" >/dev/null 2>&1; then
        exit 0
      fi
      root=$(dirname -- "$dest")
      mkdir -p -- "$root"
      staging=$(mktemp -d -- "$root/.plywood-theme.XXXXXXXX")
      trap 'rm -rf -- "$staging"' EXIT
      cp -r --no-preserve=mode -- "$src" "$staging/theme"
      if [ -e "$dest" ] || [ -L "$dest" ]; then
        mv --exchange --no-copy -T -- "$staging/theme" "$dest"
      else
        mv --no-copy -T -- "$staging/theme" "$dest"
      fi
    '';
  };
  flatpakOverrides = {
    filesystems = [
      "${flatpakThemeDir}:ro"
      "${cfg.renderedDir}:ro"
    ];
    theme = "plywood";
  };
in
{
  options.programs.plywood.targets.gtk = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.fonts.sansSerif != null;
      defaultText = lib.literalExpression "config.programs.plywood.fonts.sansSerif != null";
      description = ''
        Set the GTK UI font (`org.gnome.desktop.interface` `font-name`)
        through dconf. Needs `fonts.sansSerif`.
      '';
    };
    colors.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Theme GTK 3 and GTK 4 colors, and set the portal color-scheme and
        the libadwaita accent through dconf. The CSS applies when an app
        starts. Polarity and the named accent update live. On by default,
        as in Stylix.
      '';
    };
    flatpak.enable = lib.mkOption {
      type = lib.types.bool;
      default = target.colors.enable;
      defaultText = lib.literalExpression "config.programs.plywood.targets.gtk.colors.enable";
      description = ''
        Theme Flatpak apps. Installs `~/.themes/plywood` (the GTK base
        theme with Plywood's CSS) at activation, and sets global Flatpak
        overrides: `GTK_THEME=plywood` and read-only access to the theme
        and the rendered directory. Apps pick up a preview when they
        start. Needs `colors.enable`. On when colors are on, as in Stylix.
        Replaces Stylix's Flatpak support.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = target.enable -> cfg.fonts.sansSerif != null;
            message = "programs.plywood.targets.gtk needs programs.plywood.fonts.sansSerif.";
          }
          {
            assertion = target.flatpak.enable -> target.colors.enable;
            message = "programs.plywood.targets.gtk.flatpak needs programs.plywood.targets.gtk.colors.enable.";
          }
        ];
      }

      (lib.mkIf target.enable {
        programs.plywood.internal.targets = [
          {
            name = "gtk-font";
            output = "gtk-font.txt";
          }
        ];
        programs.plywood.internal.recordOutputs = [ "gtk-font.txt" ];
      })

      (lib.mkIf target.colors.enable {
        programs.plywood.internal.targets = [
          {
            name = "gtk";
            output = "gtk.css";
          }
          {
            name = "gtk-scheme";
            output = "gtk-scheme.txt";
          }
          {
            name = "gtk-accent";
            output = "gtk-accent.txt";
          }
        ];
        programs.plywood.internal.recordOutputs = [
          "gtk-scheme.txt"
          "gtk-accent.txt"
        ];
      })

      # Stylix owns gtk.css when its module is imported, and ignores
      # gtk.extraCss. The `options ? stylix` check has to sit in
      # optionalAttrs, or defining `stylix` recurses.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf (target.colors.enable && cfg.stylix.enable) {
          stylix.targets.gtk.extraCss = gtkImport;
        }
      ))
      (lib.mkIf (target.colors.enable && !(cfg.stylix.enable && options ? stylix)) {
        gtk.enable = lib.mkDefault true;
        gtk.gtk3.extraCss = gtkImport;
        gtk.gtk4.extraCss = gtkImport;
        # Stylix sets this when its GTK target is on. Without Stylix,
        # Plywood owns the base theme.
        gtk.theme = lib.mkDefault {
          package = pkgs.adw-gtk3;
          name = "adw-gtk3";
        };
      })
      (lib.mkIf (target.colors.enable && cfg.fonts.sansSerif != null) {
        programs.plywood.internal.targets = [
          {
            name = "gtk2";
            output = "gtk2.rc";
          }
        ];
        gtk.gtk2.extraConfig = ''
          include "${cfg.renderedDir}/gtk2.rc"
        '';
      })

      (lib.mkIf target.flatpak.enable {
        home.activation.plywoodFlatpakTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          if ! run ${lib.getExe installFlatpakTheme} ${flatpakTheme} ${lib.escapeShellArg flatpakThemeDir}; then
            echo "plywood: could not install the Flatpak theme in ${flatpakThemeDir}" >&2
          fi
        '';
      })
      # Stylix writes the same global overrides, pointing at its own theme.
      (lib.optionalAttrs (options ? stylix.targets.gtk.flatpakSupport) (
        lib.mkIf target.flatpak.enable {
          stylix.targets.gtk.flatpakSupport.enable = false;
        }
      ))
      # nix-flatpak merges overrides from several modules. Without it, the
      # overrides file belongs to this module.
      (lib.optionalAttrs (options ? services.flatpak.overrides) (
        lib.mkIf target.flatpak.enable {
          services.flatpak.overrides.global = {
            Context.filesystems = flatpakOverrides.filesystems;
            Environment.GTK_THEME = flatpakOverrides.theme;
          };
        }
      ))
      (lib.optionalAttrs (!(options ? services.flatpak.overrides)) (
        lib.mkIf target.flatpak.enable {
          xdg.dataFile."flatpak/overrides/global".text = ''
            [Context]
            filesystems=${lib.concatStringsSep ";" flatpakOverrides.filesystems}

            [Environment]
            GTK_THEME=${flatpakOverrides.theme}
          '';
        }
      ))
    ]
  );
}
