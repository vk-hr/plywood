# NixOS module: `programs.plywood`.
#
# Feeds the pinned theme and fonts to NixOS-level Stylix, and exposes its
# semantic colors as `config.lib.plywood.semantic`, so system targets
# such as the console, the greeter, and the boot loader follow `plywood pin`
# after a rebuild. They cannot preview; they change only at rebuild. Also
# passes the same settings to Home Manager users as defaults, so they are
# declared once.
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

  # A Home Manager module. Its own shape must not depend on `options`, so
  # the check sits under `config`.
  shared =
    { options, ... }:
    {
      config = lib.optionalAttrs (options ? programs && options.programs ? plywood) {
        programs.plywood = {
          appearance = lib.mapAttrs (_: lib.mkDefault) cfg.appearance;
          stateFile = lib.mkDefault cfg.stateFile;
          schemeDirs = lib.mkDefault cfg.schemeDirs;
          cursor = lib.mkDefault cfg.cursor;
          icons = lib.mkDefault cfg.icons;
          opacity = lib.mapAttrs (_: lib.mkDefault) cfg.opacity;
          fonts =
            lib.mapAttrs (_: lib.mkDefault) (
              lib.getAttrs (
                common.roles
                ++ [
                  "emoji"
                  "candidates"
                ]
              ) cfg.fonts
            )
            // {
              sizes = lib.mapAttrs (_: lib.mkDefault) cfg.fonts.sizes;
            };
          semantic = lib.mapAttrs (
            name: value: if name == "hues" then lib.mapAttrs (_: lib.mkDefault) value else lib.mkDefault value
          ) cfg.semantic;
        };
      };
    };
in
{
  imports = import ./autoload.nix { inherit lib; } "nixos";

  options.programs.plywood = common.options // {
    enable = lib.mkEnableOption "Plywood's pinned theme for NixOS-level Stylix";

    stylix.enable = lib.mkOption {
      type = lib.types.bool;
      default = options ? stylix;
      defaultText = lib.literalMD "whether the Stylix module is imported";
      description = ''
        Set `stylix.base16Scheme`, `stylix.polarity`, `stylix.fonts.<role>`
        (with `emoji`), `stylix.fonts.sizes`, `stylix.cursor`,
        `stylix.icons`, and `stylix.opacity` from the pinned state and
        options. Remove your own definitions of these; they would conflict.
      '';
    };

    homeManager.shareSettings = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Pass `appearance`, `stateFile`, `schemeDirs`, `cursor`, `icons`,
        `opacity`, `fonts`, and `semantic` to every
        Home Manager user's `programs.plywood` as defaults. Users still
        import the Home Manager module and set `enable` and `statePath`.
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
            assertion = cfg.appearance.wallpaper == null || lib.hasPrefix "/" cfg.appearance.wallpaper;
            message = "programs.plywood.appearance.wallpaper must be an absolute path.";
          }
        ];

        # For system apps configured in Nix (boot loader, greeter).
        lib.plywood.semantic = resolved.semantic;
        lib.plywood.palette = resolved.palette;
        lib.plywood.polarity = resolved.polarity;
        lib.plywood.fonts = resolved.fonts // {
          inherit (cfg.fonts) sizes;
        };
      }

      (lib.optionalAttrs (options ? stylix) (lib.mkIf cfg.stylix.enable { stylix = resolved.stylix; }))

      (lib.optionalAttrs (options ? home-manager) (
        lib.mkIf cfg.homeManager.shareSettings { home-manager.sharedModules = [ shared ]; }
      ))
    ]
  );
}
