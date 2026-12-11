# Home Manager module: `programs.plywood`.
#
# The generation pins a theme: `stateFile` (a copy of the repo state file),
# or the declared `appearance`. Activation applies it and drops any runtime
# preview. The module writes the manifest, wires target includes once, and
# feeds the pinned theme to Stylix.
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

  targets =
    lib.optional cfg.targets.kitty.enable { name = "kitty"; }
    ++ lib.optional cfg.targets.btop.enable { name = "btop"; };

  manifest = pkgs.writeText "plywood-manifest.json" (
    builtins.toJSON (
      {
        version = 1;
        inherit (cfg) statePath autoPin;
        previewPath = "${config.xdg.stateHome}/plywood/preview.json";
        inherit renderedDir;
        schemeDirs = map toString cfg.schemeDirs;
        appearance = lib.filterAttrs (_: value: value != null) cfg.appearance;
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
        ];

        home.packages = [ cfg.package ];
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
        programs.kitty.extraConfig = lib.mkAfter ''
          include ${renderedDir}/kitty.conf
        '';
      })

      (lib.mkIf cfg.targets.btop.enable {
        programs.btop.settings.color_theme = "plywood";
        # btop only reads themes from its themes folders.
        xdg.configFile."btop/themes/plywood.theme".source =
          config.lib.file.mkOutOfStoreSymlink "${renderedDir}/btop.theme";
      })

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable {
          stylix = {
            polarity = if pinned == null then cfg.appearance.polarity else pinned.polarity;
            base16Scheme =
              if pinned == null then declaredScheme cfg.appearance.polarity else plywoodLib.stylixScheme pinned;
            targets.kitty.colors.enable = lib.mkIf cfg.targets.kitty.enable false;
            targets.btop.colors.enable = lib.mkIf cfg.targets.btop.enable false;
          };
        }
      ))
    ]
  );
}
