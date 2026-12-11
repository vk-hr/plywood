# Home Manager module: `programs.plywood`.
#
# The generation pins a theme: `stateFile` (a copy of the repo state file),
# or the declared `appearance`. Activation applies it and drops any runtime
# preview. The module writes the manifest, wires target includes once, and
# feeds the pinned theme and fonts to Stylix.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  plywoodLib = import ./lib.nix { inherit lib; };

  renderedDir = "${config.xdg.cacheHome}/plywood/rendered";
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
  roles = [
    "monospace"
    "sansSerif"
    "serif"
  ];
  declaredFonts = lib.filterAttrs (_: font: font != null) (lib.getAttrs roles cfg.fonts);
  fontChoices = lib.attrValues declaredFonts ++ cfg.fonts.candidates;
  pinnedFonts = if pinned == null then { } else pinned.fonts or { };
  # The pinned font for a declared role, with its package. A font no longer
  # offered falls back to the declared one. Mirrors `Fonts::within` in
  # plywood-core.
  pinnedFont =
    role: declared:
    let
      name = pinnedFonts.${role} or declared.name;
    in
    lib.findFirst (font: font.name == name)
      (lib.warn "programs.plywood: the pinned ${role} font `${name}` is no longer declared or a candidate; using `${declared.name}`" declared)
      fontChoices;

  kittyFont = cfg.targets.kitty.enable && cfg.fonts.monospace != null;
  zedTheme = "${config.xdg.configHome}/zed/themes/plywood.json";

  targets =
    lib.optional cfg.targets.kitty.enable { name = "kitty"; }
    ++ lib.optional kittyFont { name = "kitty-font"; }
    ++ lib.optional cfg.targets.btop.enable { name = "btop"; }
    ++ lib.optional cfg.targets.gtk.enable { name = "gtk-font"; }
    ++ lib.optional cfg.targets.niri.enable { name = "niri"; }
    ++ lib.optional cfg.targets.zed.enable {
      name = "zed";
      # Zed watches its themes folder, not the file the link points to.
      # Touching the link itself is an event there.
      reload = [
        "touch"
        "-h"
        zedTheme
      ];
    }
    ++ lib.optional cfg.targets.screws.enable { name = "screws"; };

  manifest = pkgs.writeText "plywood-manifest.json" (
    builtins.toJSON (
      {
        version = 1;
        inherit (cfg) statePath autoPin;
        previewPath = "${config.xdg.stateHome}/plywood/preview.json";
        inherit renderedDir;
        schemeDirs = map toString cfg.schemeDirs;
        appearance = lib.filterAttrs (_: value: value != null) cfg.appearance;
        fonts = lib.mapAttrs (_: font: font.name) declaredFonts // {
          candidates = lib.unique (map (font: font.name) fontChoices);
          sizes.applications = cfg.fonts.sizes.applications;
        };
        inherit targets;
      }
      // lib.optionalAttrs (cfg.stateFile != null) {
        # Interpolation copies the file into the store, so the generation
        # keeps the exact state it was built with.
        pinnedState = "${cfg.stateFile}";
      }
    )
  );

  # With autoPin, an unbuilt preview survives a reboot; see AGENTS.md.
  activate = lib.escapeShellArgs [
    (lib.getExe cfg.package)
    "--manifest"
    "${manifest}"
    (if cfg.autoPin then "apply" else "reset")
  ];
in
{
  options.programs.plywood = {
    enable = lib.mkEnableOption "Plywood live theming";

    package = lib.mkOption {
      type = lib.types.package;
      description = "The plywood package.";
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
    };

    statePath = lib.mkOption {
      type = lib.types.str;
      example = "/home/me/nixos-config/plywood/theme-state.json";
      description = ''
        Absolute path of the repo state file in a writable checkout of your
        config. `plywood pin` writes it. Its folder must exist.
      '';
    };

    stateFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = lib.literalExpression "./plywood/theme-state.json";
      description = ''
        The same file as `statePath`, as a path in your flake. The generation
        pins it. Set it after the first `plywood pin`, and `git add` the file.
        When null, the generation pins `appearance`.
      '';
    };

    autoPin = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Write every theme change to `statePath`, so the next rebuild pins it
        without `plywood pin`. Any rebuild then pins the last preview.
      '';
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
            More fonts to install, so previews can pick them with
            `plywood font set`. Declared fonts are candidates too.
          '';
        };
        sizes.applications = lib.mkOption {
          type = lib.types.number;
          default = if options ? stylix then config.stylix.fonts.sizes.applications else 11;
          defaultText = lib.literalMD "Stylix's `fonts.sizes.applications`, else 11";
          description = "GTK UI font size in points. Previews keep it.";
        };
      };

    renderedDir = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = renderedDir;
      defaultText = lib.literalExpression ''"''${config.xdg.cacheHome}/plywood/rendered"'';
      description = ''
        Where Plywood renders target files, for configs that include them
        (niri) and for other modules (Screws).
      '';
    };

    stylix.enable = lib.mkOption {
      type = lib.types.bool;
      default = options ? stylix;
      defaultText = lib.literalMD "whether the Stylix module is imported";
      description = ''
        Feed the pinned theme to Stylix (`base16Scheme`, `polarity`), and
        turn off Stylix colors for targets Plywood themes.
      '';
    };

    targets = {
      kitty.enable = lib.mkOption {
        type = lib.types.bool;
        default = config.programs.kitty.enable;
        defaultText = lib.literalExpression "config.programs.kitty.enable";
        description = "Theme kitty. kitty >= 0.47.1 reloads the include on its own.";
      };
      btop.enable = lib.mkOption {
        type = lib.types.bool;
        default = config.programs.btop.enable;
        defaultText = lib.literalExpression "config.programs.btop.enable";
        description = "Theme btop. Reloads with `SIGUSR2` (btop >= 1.3.1).";
      };
      niri.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Render `''${renderedDir}/niri.kdl` with focus-ring and border
          colors. Add `include optional=true "<file>"` at the end of your
          niri config (niri >= 26.04); niri reloads it on change.
        '';
      };
      zed.enable = lib.mkOption {
        type = lib.types.bool;
        default = config.programs.zed-editor.enable;
        defaultText = lib.literalExpression "config.programs.zed-editor.enable";
        description = "Theme Zed with a live-reloading theme named Plywood.";
      };
      screws.enable = lib.mkOption {
        type = lib.types.bool;
        default = config.programs.screws.enable or false;
        defaultText = lib.literalExpression "config.programs.screws.enable";
        description = ''
          Render the theme on screen for Screws (`''${renderedDir}/screws.json`)
          and run `screws ctl theme reload`.
        '';
      };
      gtk.enable = lib.mkOption {
        type = lib.types.bool;
        default = cfg.fonts.sansSerif != null;
        defaultText = lib.literalExpression "config.programs.plywood.fonts.sansSerif != null";
        description = ''
          Set the GTK UI font (`org.gnome.desktop.interface` `font-name`)
          through dconf. Needs `fonts.sansSerif`.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = cfg.appearance.${cfg.appearance.polarity} != null;
            message = "programs.plywood.appearance.${cfg.appearance.polarity} must name a scheme.";
          }
          {
            assertion = lib.hasPrefix "/" cfg.statePath;
            message = "programs.plywood.statePath must be an absolute path.";
          }
          {
            assertion = cfg.targets.gtk.enable -> cfg.fonts.sansSerif != null;
            message = "programs.plywood.targets.gtk needs programs.plywood.fonts.sansSerif.";
          }
        ];

        # Previews can only pick installed fonts.
        home.packages = [ cfg.package ] ++ map (font: font.package) fontChoices;
        fonts.fontconfig.enable = lib.mkIf (fontChoices != [ ]) (lib.mkDefault true);
        xdg.configFile."plywood/manifest.json".source = manifest;

        home.activation.plywood = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          if ! run --quiet ${activate}; then
            echo "plywood: could not apply the pinned theme; see \`plywood status\`" >&2
          fi
        '';

        # As a NixOS module, Home Manager runs activation at boot. Standalone
        # Home Manager does not, so this service applies the theme at login.
        systemd.user.services.plywood-login = lib.mkIf (!config.submoduleSupport.enable) {
          Unit.Description = "Apply the theme pinned by the Home Manager generation";
          Service = {
            Type = "oneshot";
            ExecStart = activate;
          };
          Install.WantedBy = [ "default.target" ];
        };
      }

      (lib.mkIf cfg.targets.kitty.enable {
        # After Stylix's `font_family`, so the previewed font wins. Stylix
        # keeps the size.
        programs.kitty.extraConfig = lib.mkAfter (
          "include ${renderedDir}/kitty.conf\n"
          + lib.optionalString kittyFont "include ${renderedDir}/kitty-font.conf\n"
        );
      })

      (lib.mkIf cfg.targets.btop.enable {
        programs.btop.settings.color_theme = "plywood";
        # btop only reads themes from its themes folders.
        xdg.configFile."btop/themes/plywood.theme".source =
          config.lib.file.mkOutOfStoreSymlink "${renderedDir}/btop.theme";
      })

      (lib.mkIf cfg.targets.zed.enable {
        programs.zed-editor.userSettings.theme = "Plywood";
        xdg.configFile."zed/themes/plywood.json".source =
          config.lib.file.mkOutOfStoreSymlink "${renderedDir}/zed.json";
      })

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable {
          stylix = {
            polarity = if pinned == null then cfg.appearance.polarity else pinned.polarity;
            base16Scheme =
              if pinned == null then declaredScheme cfg.appearance.polarity else plywoodLib.stylixScheme pinned;
            targets.kitty.colors.enable = lib.mkIf cfg.targets.kitty.enable false;
            targets.btop.colors.enable = lib.mkIf cfg.targets.btop.enable false;
            targets.zed.colors.enable = lib.mkIf cfg.targets.zed.enable false;
            fonts = lib.mapAttrs pinnedFont declaredFonts;
          };
        }
      ))
    ]
  );
}
