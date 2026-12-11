# Home Manager module: `programs.plywood`.
#
# The generation pins a theme: `stateFile` (a copy of the repo state file),
# or the declared `appearance`. Activation applies it and drops any runtime
# preview. The module writes the manifest, wires target includes once,
# feeds the pinned theme and fonts to Stylix, and exposes the pinned
# semantic colors as `config.lib.plywood.semantic`.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  common = import ./common.nix { inherit lib pkgs; };
  resolved = common.resolve cfg;
  inherit (resolved) declaredFonts fontChoices;

  renderedDir = "${config.xdg.cacheHome}/plywood/rendered";

  kittyFont = cfg.targets.kitty.enable && cfg.fonts.monospace != null;
  zedTheme = "${config.xdg.configHome}/zed/themes/plywood.json";
  gtkImport = ''@import url("${renderedDir}/gtk.css");'';
  qtScheme = "${config.xdg.configHome}/qt6ct/colors/plywood.conf";

  # Default output of each built-in. A custom target that reuses one fails
  # at load, and the daemon service would then restart forever.
  builtinOutput = {
    kitty = "kitty.conf";
    kitty-font = "kitty-font.conf";
    btop = "btop.theme";
    gtk = "gtk.css";
    gtk-scheme = "gtk-scheme.txt";
    gtk-accent = "gtk-accent.txt";
    gtk-font = "gtk-font.txt";
    qt = "qt6ct-colors.conf";
    niri = "niri.kdl";
    zed = "zed.json";
    screws = "screws.json";
  };

  templateFile =
    name: spec:
    if builtins.isPath spec.template then
      spec.template
    else
      pkgs.writeText "plywood-${name}.mustache" spec.template;

  customTargets = lib.mapAttrsToList (name: spec: {
    inherit name;
    template = "${templateFile name spec}";
    inherit (spec) output reload;
  }) cfg.targets.custom;

  builtinTargets =
    lib.optional cfg.targets.kitty.enable { name = "kitty"; }
    ++ lib.optional kittyFont { name = "kitty-font"; }
    ++ lib.optional cfg.targets.btop.enable { name = "btop"; }
    ++ lib.optional cfg.targets.gtk.enable { name = "gtk-font"; }
    ++ lib.optionals cfg.targets.gtk.colors.enable [
      { name = "gtk"; }
      { name = "gtk-scheme"; }
      { name = "gtk-accent"; }
    ]
    ++ lib.optional cfg.targets.qt.enable { name = "qt"; }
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

  targets = builtinTargets ++ customTargets;

  manifest = pkgs.writeText "plywood-manifest.json" (
    builtins.toJSON (
      {
        version = 1;
        inherit (cfg) statePath autoPin;
        previewPath = "${config.xdg.stateHome}/plywood/preview.json";
        inherit renderedDir;
        schemeDirs = map toString cfg.schemeDirs;
        appearance = lib.filterAttrs (_: value: value != null) cfg.appearance;
        semantic = resolved.manifestSemantic;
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
  options.programs.plywood = lib.recursiveUpdate common.options {
    enable = lib.mkEnableOption "Plywood live theming";

    package = lib.mkOption {
      type = lib.types.package;
      description = "The plywood package.";
    };

    statePath = lib.mkOption {
      type = lib.types.str;
      example = "/home/me/nixos-config/plywood/theme-state.json";
      description = ''
        Absolute path of the repo state file in a writable checkout of your
        config. `plywood pin` writes it. Its folder must exist.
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

    fonts.sizes.applications = lib.mkOption {
      type = lib.types.number;
      default = if options ? stylix then config.stylix.fonts.sizes.applications else 11;
      defaultText = lib.literalMD "Stylix's `fonts.sizes.applications`, else 11";
      description = "GTK UI font size in points. Previews keep it.";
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

    daemon.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run the theme daemon at login. The CLI uses it when it is up, and
        runs the engine itself when it is not.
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
        default = config.programs.zed-editor.enable or false;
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
      gtk.colors.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Theme GTK 3 and GTK 4 colors, and set the portal color-scheme and
          the libadwaita accent through dconf. The CSS applies when an app
          starts. Polarity and the named accent update live.
        '';
      };
      qt.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Render a qt6ct palette and select it. Qt apps pick it up when they
          start. Turns off Stylix's Qt target, which themes Qt through Kvantum
          instead.
        '';
      };
      custom = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              template = lib.mkOption {
                type = lib.types.either lib.types.lines lib.types.path;
                description = "Mustache template, as a string or a file.";
              };
              output = lib.mkOption {
                type = lib.types.str;
                example = "foot.ini";
                description = "Output file, relative to `renderedDir`.";
              };
              reload = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                example = [
                  "pkill"
                  "-USR1"
                  "-x"
                  "foot"
                ];
                description = "Reload argv. Empty skips reload.";
              };
            };
          }
        );
        default = { };
        example = lib.literalExpression ''
          {
            foot = {
              output = "foot.ini";
              template = '''
                [colors]
                background={{background-hex}}
                foreground={{foreground-hex}}
              ''';
            };
          }
        '';
        description = ''
          Extra live targets. Plywood renders each template into
          `renderedDir`. Wire the app's include yourself.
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
          {
            assertion = cfg.appearance.wallpaper == null || lib.hasPrefix "/" cfg.appearance.wallpaper;
            message = "programs.plywood.appearance.wallpaper must be an absolute path.";
          }
          {
            assertion = lib.all (name: builtins.match "[A-Za-z0-9][A-Za-z0-9_-]*" name != null) (
              lib.attrNames cfg.targets.custom
            );
            message = "programs.plywood.targets.custom names must match [A-Za-z0-9][A-Za-z0-9_-]*.";
          }
          {
            assertion = lib.all (
              spec: spec.output != "" && !lib.hasPrefix "/" spec.output && !lib.hasInfix ".." spec.output
            ) (lib.attrValues cfg.targets.custom);
            message = "programs.plywood.targets.custom output must be a relative path without `..`.";
          }
          {
            assertion =
              lib.intersectLists (lib.attrNames cfg.targets.custom) (map (target: target.name) builtinTargets)
              == [ ];
            message = "A programs.plywood.targets.custom name collides with a built-in target.";
          }
          {
            assertion =
              lib.intersectLists (map (spec: spec.output) (lib.attrValues cfg.targets.custom)) (
                map (target: builtinOutput.${target.name}) builtinTargets
              ) == [ ];
            message = "A programs.plywood.targets.custom output collides with a built-in target.";
          }
        ];

        # Previews can only pick installed fonts.
        home.packages = [ cfg.package ] ++ map (font: font.package) fontChoices;
        fonts.fontconfig.enable = lib.mkIf (fontChoices != [ ]) (lib.mkDefault true);
        xdg.configFile."plywood/manifest.json".source = manifest;

        # For apps configured in Nix. They follow the pinned theme, so they
        # change at rebuild, not with previews.
        lib.plywood.semantic = resolved.semantic (
          if options ? stylix then config.lib.stylix.colors.withHashtag else null
        );

        home.activation.plywood = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          if ! run --quiet ${activate}; then
            echo "plywood: could not apply the pinned theme; see \`plywood status\`" >&2
          fi
        '';

        # As a NixOS module, Home Manager runs activation at boot. Standalone
        # Home Manager does not, so this service applies the theme at login.
        systemd.user.services.plywood = lib.mkIf cfg.daemon.enable {
          Unit.Description = "Plywood theme daemon";
          Service = {
            ExecStart = "${lib.getExe cfg.package} --manifest ${manifest} daemon";
            Restart = "on-failure";
            RestartSec = 1;
          };
          Install.WantedBy = [ "default.target" ];
        };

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
        # A default, so a theme the user sets wins without a conflict.
        programs.zed-editor.userSettings.theme = lib.mkDefault "Plywood";
        xdg.configFile."zed/themes/plywood.json".source =
          config.lib.file.mkOutOfStoreSymlink "${renderedDir}/zed.json";
      })

      # Stylix owns gtk.css when its module is imported, and ignores
      # gtk.extraCss. The `options ? stylix` check has to sit in
      # optionalAttrs, or defining `stylix` recurses.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf (cfg.targets.gtk.colors.enable && cfg.stylix.enable) {
          stylix.targets.gtk.extraCss = gtkImport;
        }
      ))
      (lib.mkIf (cfg.targets.gtk.colors.enable && !(cfg.stylix.enable && options ? stylix)) {
        gtk.enable = lib.mkDefault true;
        gtk.gtk3.extraCss = gtkImport;
        gtk.gtk4.extraCss = gtkImport;
      })

      (lib.mkIf cfg.targets.qt.enable {
        qt.enable = lib.mkDefault true;
        qt.platformTheme.name = lib.mkDefault "qtct";
        # Fusion uses the qt6ct palette. Kvantum, Stylix's choice, does not.
        qt.style.name = lib.mkDefault "Fusion";
        qt.qt6ctSettings.Appearance = {
          custom_palette = true;
          color_scheme_path = qtScheme;
        };
        xdg.configFile."qt6ct/colors/plywood.conf".source =
          config.lib.file.mkOutOfStoreSymlink "${renderedDir}/qt6ct-colors.conf";
      })

      # Disabling Stylix's Qt target also drops its font and icon lines.
      # Copy those across so only the palette changes hands.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf (cfg.targets.qt.enable && cfg.stylix.enable) {
          qt.qt6ctSettings = {
            Appearance.icon_theme =
              if config.stylix.polarity == "dark" then config.stylix.icons.dark else config.stylix.icons.light;
            Fonts = lib.filterAttrs (_: value: value != null) {
              fixed =
                if config.stylix.fonts.monospace == null then
                  null
                else
                  ''"${config.stylix.fonts.monospace.name},${toString config.stylix.fonts.sizes.applications}"'';
              general =
                if config.stylix.fonts.sansSerif == null then
                  null
                else
                  ''"${config.stylix.fonts.sansSerif.name},${toString config.stylix.fonts.sizes.applications}"'';
            };
          };
        }
      ))

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable {
          stylix = resolved.stylix // {
            targets.kitty.colors.enable = lib.mkIf cfg.targets.kitty.enable false;
            targets.btop.colors.enable = lib.mkIf cfg.targets.btop.enable false;
            targets.zed.colors.enable = lib.mkIf cfg.targets.zed.enable (lib.mkDefault false);
            targets.qt.enable = lib.mkIf cfg.targets.qt.enable false;
          };
        }
      ))
    ]
  );
}
