# Evaluates the Home Manager module with and without Stylix, checks the
# generated options, and runs `plywood` against the generated manifests.
{
  pkgs,
  home-manager,
  stylix,
  homeModule,
  plywood,
}:
let
  inherit (pkgs) lib;

  evalHome =
    modules:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        homeModule
        {
          home = {
            username = "test";
            homeDirectory = "/home/test";
            stateVersion = "25.11";
          };
          programs.kitty.enable = true;
          programs.btop.enable = true;
          programs.zed-editor.enable = true;
          programs.plywood = {
            enable = true;
            statePath = "/home/test/config/plywood/theme-state.json";
            appearance = {
              dark = "gruvbox-dark-hard";
              light = "gruvbox-light-hard";
            };
          };
        }
      ]
      ++ modules;
    }).config;

  plain = evalHome [ ];
  styled = evalHome [
    stylix.homeModules.stylix
    {
      stylix.enable = true;
      stylix.enableReleaseChecks = false;
      programs.plywood = {
        # Pins "Liberation Mono" for monospace and no sansSerif.
        stateFile = ./theme-state.json;
        fonts = {
          monospace = {
            name = "DejaVu Sans Mono";
            package = pkgs.dejavu_fonts;
          };
          sansSerif = {
            name = "DejaVu Sans";
            package = pkgs.dejavu_fonts;
          };
          candidates = [
            {
              name = "Liberation Mono";
              package = pkgs.liberation_ttf;
            }
          ];
        };
      };
    }
  ];
  autoPin = evalHome [ { programs.plywood.autoPin = true; } ];
  # The pinned "Liberation Mono" is no longer a candidate.
  dropped = evalHome [
    stylix.homeModules.stylix
    {
      stylix.enable = true;
      stylix.enableReleaseChecks = false;
      programs.plywood = {
        stateFile = ./theme-state.json;
        fonts.monospace = {
          name = "DejaVu Sans Mono";
          package = pkgs.dejavu_fonts;
        };
      };
    }
  ];
  # What the NixOS module sets for each user.
  submodule = evalHome [ { submoduleSupport.enable = true; } ];

  manifest = config: config.xdg.configFile."plywood/manifest.json".source;
  activation = config: config.home.activation.plywood.data;

  expectations = {
    "kitty includes the rendered file" =
      lib.hasInfix "include /home/test/.cache/plywood/rendered/kitty.conf" plain.programs.kitty.extraConfig;
    "btop uses the plywood theme" = plain.programs.btop.settings.color_theme == "plywood";
    "activation resets" = lib.hasInfix " reset; then" (activation plain);
    "autoPin activation applies" = lib.hasInfix " apply; then" (activation autoPin);
    "standalone applies at login" = plain.systemd.user.services ? plywood-login;
    "NixOS module skips the login service" = !(submodule.systemd.user.services ? plywood-login);
    "stylix is off without its module" = !plain.programs.plywood.stylix.enable;
    "stylix gets the pinned polarity" = styled.stylix.polarity == "light";
    "stylix gets the pinned scheme" = styled.stylix.base16Scheme.slug == "gruvbox-light-hard";
    "stylix kitty colors are off" = !styled.stylix.targets.kitty.colors.enable;
    "stylix btop colors are off" = !styled.stylix.targets.btop.colors.enable;
    "stylix includes no kitty theme" =
      !lib.hasInfix "include /nix/store" styled.programs.kitty.extraConfig;
    "no fonts declared, no kitty font" = !lib.hasInfix "kitty-font" plain.programs.kitty.extraConfig;
    "kitty includes the font after colors" =
      lib.hasSuffix "kitty.conf\ninclude /home/test/.cache/plywood/rendered/kitty-font.conf\n" styled.programs.kitty.extraConfig;
    "stylix gets the pinned font" = styled.stylix.fonts.monospace.name == "Liberation Mono";
    "stylix gets its package" = styled.stylix.fonts.monospace.package == pkgs.liberation_ttf;
    "stylix gets declared fonts for unpinned roles" =
      styled.stylix.fonts.sansSerif.name == "DejaVu Sans";
    "a dropped candidate falls back to the declared font" =
      dropped.stylix.fonts.monospace.name == "DejaVu Sans Mono";
    "candidates are installed" = lib.elem pkgs.liberation_ttf styled.home.packages;
    "renderedDir is exposed" =
      plain.programs.plywood.renderedDir == "/home/test/.cache/plywood/rendered";
    "niri is opt-in" = !plain.programs.plywood.targets.niri.enable;
    "zed uses the Plywood theme" = plain.programs.zed-editor.userSettings.theme == "Plywood";
    "zed theme links out of the store" = plain.xdg.configFile."zed/themes/plywood.json".source != null;
    "stylix zed colors are off" = !styled.stylix.targets.zed.colors.enable;
    "screws is off without its module" = !plain.programs.plywood.targets.screws.enable;
    "gtk follows sansSerif" =
      styled.programs.plywood.targets.gtk.enable && !plain.programs.plywood.targets.gtk.enable;
  };
  failed = lib.attrNames (lib.filterAttrs (_: ok: !ok) expectations);
in
assert lib.assertMsg (failed == [ ]) "home-module: failed: ${lib.concatStringsSep ", " failed}";
pkgs.runCommand "plywood-home-module" { } ''
  plywood=${lib.getExe plywood}
  $plywood --manifest ${manifest plain} target list
  $plywood --manifest ${manifest plain} status | grep -q 'source:   declared appearance'
  $plywood --manifest ${manifest styled} status | grep -q 'scheme:   gruvbox-light-hard'
  $plywood --manifest ${manifest styled} status | grep -q 'source:   pinned by this generation'
  $plywood --manifest ${manifest styled} status | grep -q 'fonts:    monospace=Liberation Mono, sansSerif=DejaVu Sans'
  $plywood --manifest ${manifest styled} font list | grep -q 'Liberation Mono.(monospace)'
  $plywood --manifest ${manifest styled} target list | grep -q 'dconf write /org/gnome/desktop/interface/font-name'
  $plywood --manifest ${manifest plain} target list | grep -q 'reload: touch -h /home/test/.config/zed/themes/plywood.json'
  touch $out
''
