# Options and logic shared by the Home Manager and NixOS modules: what the
# generation pins, and the Stylix settings that follow from it.
{ lib, pkgs }:
let
  plywoodLib = import ./lib.nix { inherit lib; };

  roles = [
    "monospace"
    "sansSerif"
    "serif"
  ];

  # Semantic roles and hues with their default palette keys. Mirrors
  # `ROLES` and `Hue` in plywood-core.
  semanticRoles = {
    background = "base00";
    backgroundAlt = "base01";
    selection = "base02";
    border = "base03";
    foreground = "base05";
    foregroundAlt = "base04";
    foregroundMuted = "base03";
    foregroundOnAccent = "base00";
    error = "base08";
    urgent = "base09";
    warning = "base0A";
    success = "base0B";
    info = "base0D";
  };
  hues = {
    red = "base08";
    orange = "base09";
    yellow = "base0A";
    green = "base0B";
    cyan = "base0C";
    blue = "base0D";
    purple = "base0E";
    brown = "base0F";
  };
  # Base24 keys a Base16 palette lacks fall back as in plywood-core.
  base24Fallback = {
    base10 = "base00";
    base11 = "base00";
    base12 = "base08";
    base13 = "base0A";
    base14 = "base0B";
    base15 = "base0C";
    base16 = "base0D";
    base17 = "base0E";
  };
  paletteKeys = map (i: "base" + lib.fixedWidthString 2 "0" (lib.toHexString i)) (lib.range 0 23);

  # Palette of a tinted-theming scheme YAML, as `#rrggbb`. The files are a
  # flat `palette:` map; this is that subset, not a YAML parser.
  schemePalette =
    path:
    let
      canon = key: "base${lib.toUpper (lib.removePrefix "base" key)}";
      entry =
        line:
        builtins.match ''[[:space:]]*(base[0-9A-Fa-f][0-9A-Fa-f])[[:space:]]*:[[:space:]]*['"]?#?([0-9A-Fa-f]{6})['"]?.*'' line;
      dropUntilPalette =
        lines:
        if lines == [ ] then
          throw "programs.plywood: scheme `${path}` has no palette."
        else if lib.hasPrefix "palette:" (lib.trim (builtins.head lines)) then
          builtins.tail lines
        else
          dropUntilPalette (builtins.tail lines);
      parsed =
        lib.foldl'
          (
            acc: line:
            let
              match = entry line;
            in
            if acc.stop || match == null then
              acc
              // lib.optionalAttrs (match == null && lib.trim line != "" && !lib.hasPrefix "#" (lib.trim line)) {
                stop = true;
              }
            else
              acc
              // {
                colors = acc.colors // {
                  ${canon (builtins.elemAt match 0)} = "#${lib.toLower (builtins.elemAt match 1)}";
                };
              }
          )
          {
            stop = false;
            colors = { };
          }
          (dropUntilPalette (lib.splitString "\n" (builtins.readFile path)));
    in
    if parsed.colors ? base00 then
      parsed.colors
    else
      throw "programs.plywood: scheme `${path}` has no palette.";

  remapOption =
    name: key:
    lib.mkOption {
      type = lib.types.nullOr (lib.types.enum paletteKeys);
      default = null;
      example = "base02";
      description = "Palette key for `${name}`, in every scheme. Null keeps `${key}`.";
    };

  fontType = lib.types.submodule {
    options = {
      name = lib.mkOption {
        type = lib.types.str;
        example = "Inter";
        description = "Font family name, as fontconfig reports it.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        example = lib.literalExpression "pkgs.inter";
        description = "Package that provides the font.";
      };
    };
  };
in
{
  inherit roles;

  options = {
    # Manifest contributions from the modules under targets/. Not public API.
    internal.targets = lib.mkOption {
      type = lib.types.listOf lib.types.attrs;
      default = [ ];
      internal = true;
      visible = false;
      description = "Target specifications contributed by built-in target modules.";
    };

    appearance = {
      polarity = lib.mkOption {
        type = lib.types.enum [
          "dark"
          "light"
        ];
        default = "dark";
        description = "Polarity pinned when `stateFile` is unset.";
      };
      dark = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "gruvbox-dark-hard";
        description = "Dark scheme: a slug in `schemeDirs`, or a path to a scheme YAML file.";
      };
      light = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "gruvbox-light-hard";
        description = "Light scheme: a slug in `schemeDirs`, or a path to a scheme YAML file.";
      };
      accent = lib.mkOption {
        type = lib.types.enum (lib.attrNames hues);
        default = "blue";
        description = ''
          Hue behind the `accent` semantic color, pinned until a pinned
          state sets another. `plywood accent set` previews others.
        '';
      };
      wallpaper = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/home/me/Pictures/wall.png";
        description = ''
          Wallpaper path pinned when `stateFile` is unset. `plywood wallpaper
          set` previews another. Plywood stores the path; it does not extract
          a palette.
        '';
      };
    };

    semantic = lib.mapAttrs remapOption semanticRoles // {
      hues = lib.mapAttrs remapOption hues;
    };

    stateFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = lib.literalExpression "./plywood/theme-state.json";
      description = ''
        The repo state file that `plywood pin` writes, as a path in your
        flake. The generation pins it. Set it after the first `plywood pin`,
        and `git add` the file. When null, the generation pins `appearance`.
      '';
    };

    cursor = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              example = "Bibata-Modern-Classic";
              description = "Cursor theme name within the package.";
            };
            package = lib.mkOption {
              type = lib.types.package;
              example = lib.literalExpression "pkgs.bibata-cursors";
              description = "Package that provides the cursor theme.";
            };
            size = lib.mkOption {
              type = lib.types.ints.positive;
              example = 24;
              description = "Cursor size in pixels.";
            };
          };
        }
      );
      default = null;
      description = ''
        Pointer cursor. Static: it changes at rebuild, not with previews.
        Plywood sets `stylix.cursor` from it, so remove your own, and its
        `cursor` target passes it to GTK, X11, niri, and the `XCURSOR_*`
        session variables.
      '';
    };

    icons = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.submodule {
          options = {
            package = lib.mkOption {
              type = lib.types.package;
              example = lib.literalExpression "pkgs.papirus-icon-theme";
              description = "Package that provides both icon themes.";
            };
            dark = lib.mkOption {
              type = lib.types.str;
              example = "Papirus-Dark";
              description = "Icon theme for the dark polarity.";
            };
            light = lib.mkOption {
              type = lib.types.str;
              example = "Papirus";
              description = "Icon theme for the light polarity.";
            };
          };
        }
      );
      default = null;
      description = ''
        Icon themes by polarity. Plywood sets `stylix.icons` from it, so
        remove your own. Its `icons` target picks the theme for the
        polarity on screen: GTK follows previews, Qt the pinned polarity.
      '';
    };

    opacity =
      lib.mapAttrs
        (
          name: what:
          lib.mkOption {
            type = lib.types.addCheck lib.types.float (x: x >= 0.0 && x <= 1.0) // {
              description = "float between 0.0 and 1.0";
            };
            default = 1.0;
            example = 0.9;
            description = ''
              Opacity of ${what}, as in Stylix. Static: it changes at
              rebuild, not with previews. Plywood sets `stylix.opacity.${name}`
              from it, so remove your own.
            '';
          }
        )
        {
          applications = "application windows";
          desktop = "bars, docks, and other desktop elements";
          popups = "notifications, popups, and other overlays";
          terminal = "terminal backgrounds";
        };

    schemeDirs = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.path lib.types.str);
      default = [ "${pkgs.base16-schemes}/share/themes" ];
      defaultText = lib.literalExpression ''[ "''${pkgs.base16-schemes}/share/themes" ]'';
      description = "Directories searched for `<slug>.yaml` schemes, in order.";
    };

    fonts =
      lib.genAttrs roles (
        role:
        lib.mkOption {
          type = lib.types.nullOr fontType;
          default = null;
          description = ''
            Declared ${role} font, pinned until a pinned state sets another.
            Plywood themes only declared roles, and sets
            `stylix.fonts.${role}` to the pinned font.
          '';
        }
      )
      // {
        emoji = lib.mkOption {
          type = lib.types.nullOr fontType;
          default = null;
          example = lib.literalExpression ''
            { name = "Noto Color Emoji"; package = pkgs.noto-fonts-color-emoji; }
          '';
          description = ''
            Emoji font for fontconfig and `stylix.fonts.emoji`. Previews do
            not change it.
          '';
        };

        sizes =
          lib.mapAttrs
            (
              name:
              { default, what }:
              lib.mkOption {
                type = lib.types.number;
                inherit default;
                description = "Font size in points for ${what}, as in Stylix. Previews keep it.";
              }
            )
            {
              applications = {
                default = 12;
                what = "applications, such as GTK's UI font";
              };
              terminal = {
                default = 12;
                what = "terminals and text editors";
              };
              desktop = {
                default = 10;
                what = "window titles, bars, and other desktop elements";
              };
              popups = {
                default = 10;
                what = "notifications, popups, and other overlays";
              };
            };

        candidates = lib.mkOption {
          type = lib.types.listOf fontType;
          default = [ ];
          example = lib.literalExpression ''
            [
              { name = "Iosevka"; package = pkgs.iosevka; }
              { name = "Inter"; package = pkgs.inter; }
            ]
          '';
          description = ''
            More fonts a preview may pick with `plywood font set`. Home
            Manager installs them. Declared fonts are candidates too.
          '';
        };
      };
  };

  # Values derived from a `programs.plywood` config.
  resolve =
    cfg:
    let
      pinned = if cfg.stateFile == null then null else lib.importJSON cfg.stateFile;

      # Mirrors `Scheme::find`: a path, else `<slug>.yaml` or `.yml` in the
      # first scheme dir that has it.
      declaredScheme =
        polarity:
        let
          name = cfg.appearance.${polarity};
          candidates = lib.concatMap (dir: [
            "${dir}/${name}.yaml"
            "${dir}/${name}.yml"
          ]) cfg.schemeDirs;
          isPath = lib.hasInfix "/" name || lib.hasSuffix ".yaml" name || lib.hasSuffix ".yml" name;
        in
        if name == null then
          throw "programs.plywood.appearance.${polarity} must name a scheme."
        else if isPath then
          name
        else
          lib.findFirst builtins.pathExists (throw "programs.plywood: scheme `${name}` is not in schemeDirs")
            candidates;

      declaredFonts = lib.filterAttrs (_: font: font != null) (lib.getAttrs roles cfg.fonts);
      fontChoices = lib.attrValues declaredFonts ++ cfg.fonts.candidates;
      pinnedFonts = if pinned == null then { } else pinned.fonts or { };

      # The pinned font for a declared role, with its package. A font no
      # longer offered falls back to the declared one. Mirrors
      # `Fonts::within` in plywood-core.
      pinnedFont =
        role: declared:
        let
          name = pinnedFonts.${role} or declared.name;
        in
        lib.findFirst (font: font.name == name)
          (lib.warn "programs.plywood: the pinned ${role} font `${name}` is no longer declared or a candidate; using `${declared.name}`" declared)
          fontChoices;
    in
    rec {
      inherit pinned declaredFonts fontChoices;

      # `#rrggbb`, from the pinned state or the declared scheme YAML.
      palette =
        if pinned != null then
          lib.mapAttrs (_: hex: "#${hex}") pinned.palette
        else
          schemePalette (declaredScheme cfg.appearance.polarity);

      polarity = if pinned == null then cfg.appearance.polarity else pinned.polarity;

      # The pinned font (`{ name, package }`) of each declared role, plus
      # `emoji` when set. `config.lib.plywood.fonts` adds the sizes.
      fonts =
        lib.mapAttrs pinnedFont declaredFonts
        // lib.optionalAttrs (cfg.fonts.emoji != null) { inherit (cfg.fonts) emoji; };

      # Remaps for the manifest, without unset ones.
      manifestSemantic = {
        roles = lib.filterAttrs (_: key: key != null) (removeAttrs cfg.semantic [ "hues" ]);
        hues = lib.filterAttrs (_: key: key != null) cfg.semantic.hues;
      };

      # Semantic colors (`#rrggbb`) of the pinned state, as `plywood`
      # renders them. Without a pinned state, the declared scheme YAML
      # supplies the palette. Mirrors `Semantic::resolve`.
      semantic =
        let
          color = key: palette.${key} or palette.${base24Fallback.${key}};
          pick =
            defaults: remaps:
            lib.mapAttrs (name: key: color (if remaps.${name} == null then key else remaps.${name})) defaults;
          hueColors = pick hues cfg.semantic.hues;
          accent = if pinned == null then cfg.appearance.accent else pinned.accent or cfg.appearance.accent;
        in
        pick semanticRoles (removeAttrs cfg.semantic [ "hues" ])
        // {
          accent = hueColors.${accent};
          hues = hueColors;
        };

      # The pinned theme and fonts as Stylix settings.
      stylix = {
        polarity = if pinned == null then cfg.appearance.polarity else pinned.polarity;
        base16Scheme =
          if pinned == null then declaredScheme cfg.appearance.polarity else plywoodLib.stylixScheme pinned;
        fonts = fonts // {
          inherit (cfg.fonts) sizes;
        };
        inherit (cfg) opacity;
      }
      // lib.optionalAttrs (cfg.cursor != null) { inherit (cfg) cursor; }
      // lib.optionalAttrs (cfg.icons != null) {
        icons = {
          enable = true;
          inherit (cfg.icons) package dark light;
        };
      };

      # The icon theme for the pinned polarity, or null.
      iconTheme = if cfg.icons == null then null else cfg.icons.${stylix.polarity};

      # Static fontconfig defaults: the pinned fonts.
      defaultFonts = lib.mapAttrs (_: font: [ font.name ]) fonts;
    };
}
