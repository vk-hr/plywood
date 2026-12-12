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
  installedFonts = fontChoices ++ lib.optional (cfg.fonts.emoji != null) cfg.fonts.emoji;

  renderedDir = "${config.xdg.cacheHome}/plywood/rendered";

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

  targets = cfg.internal.targets ++ customTargets;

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
          inherit (cfg.fonts) sizes;
        };
        inherit targets;
      }
      // lib.optionalAttrs (cfg.icons != null) {
        icons = { inherit (cfg.icons) dark light; };
      }
      // lib.optionalAttrs (cfg.stateFile != null) {
        # Interpolation copies the file into the store, so the generation
        # keeps the exact state it was built with.
        pinnedState = "${cfg.stateFile}";
      }
    )
  );

  # With autoPin, an unbuilt preview survives a reboot; see AGENTS.md.
  # Outputs that record a value written elsewhere (dconf) are dropped first:
  # Home Manager's dconf activation resets keys an earlier generation set
  # (Stylix's `color-scheme`, say), and an unchanged record skips the write.
  removeRecords = lib.optionalString (cfg.internal.recordOutputs != [ ]) (
    "rm -f -- "
    + lib.escapeShellArgs (map (output: "${cfg.renderedDir}/${output}") cfg.internal.recordOutputs)
  );
  activate = lib.escapeShellArgs [
    (lib.getExe cfg.package)
    "--manifest"
    "${manifest}"
    (if cfg.autoPin then "apply" else "reset")
  ];
in
{
  imports = import ./autoload.nix { inherit lib; } "hm";

  options.programs.plywood = lib.recursiveUpdate common.options {
    enable = lib.mkEnableOption "Plywood live theming";

    # Outputs whose reload writes state outside the rendered dir. Not public API.
    internal.recordOutputs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      internal = true;
      visible = false;
      description = "Rendered outputs that activation removes, so their reloads run again.";
    };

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
        Feed the pinned theme, fonts, and static settings to Stylix
        (`base16Scheme`, `polarity`, `fonts.<role>` with `emoji`,
        `fonts.sizes`, `cursor`, `icons`, and `opacity`), and turn off
        Stylix colors for targets Plywood themes.
      '';
    };

    targets.custom = lib.mkOption {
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
              lib.intersectLists (lib.attrNames cfg.targets.custom) (
                map (target: target.name) cfg.internal.targets
              ) == [ ];
            message = "A programs.plywood.targets.custom name collides with a built-in target.";
          }
          {
            assertion =
              lib.intersectLists (map (spec: spec.output) (lib.attrValues cfg.targets.custom)) (
                map (target: target.output) cfg.internal.targets
              ) == [ ];
            message = "A programs.plywood.targets.custom output collides with a built-in target.";
          }
        ];

        # Previews can only pick installed fonts.
        home.packages = [ cfg.package ] ++ map (font: font.package) installedFonts;
        fonts.fontconfig.enable = lib.mkIf (installedFonts != [ ]) (lib.mkDefault true);
        xdg.configFile."plywood/manifest.json".source = manifest;

        # For apps configured in Nix. They follow the pinned theme, so they
        # change at rebuild, not with previews.
        lib.plywood.semantic = resolved.semantic;
        lib.plywood.palette = resolved.palette;
        lib.plywood.polarity = resolved.polarity;
        # The pinned fonts (`{ name, package }` by role, and `emoji`) and
        # `sizes`.
        lib.plywood.fonts = resolved.fonts // {
          inherit (cfg.fonts) sizes;
        };

        # After Home Manager's dconf writes, so Plywood's values win.
        home.activation.plywood =
          lib.hm.dag.entryAfter
            [
              "linkGeneration"
              "dconfSettings"
            ]
            ''
                  ${lib.optionalString (removeRecords != "") "run ${removeRecords}"}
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
            ExecStart = "${pkgs.writeShellScript "plywood-login" ''
              ${removeRecords}
              exec ${activate}
            ''}";
          };
          Install.WantedBy = [ "default.target" ];
        };
      }

      (lib.optionalAttrs (options ? stylix) (lib.mkIf cfg.stylix.enable { stylix = resolved.stylix; }))
    ]
  );
}
