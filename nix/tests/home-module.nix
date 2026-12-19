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
      programs.obsidian = {
        enable = true;
        package = null;
        vaults = {
          Notes.target = "Documents/My Notes";
          Work.settings.cssSnippets = [
            {
              name = "existing";
              text = "";
            }
          ];
          Archive.enable = false;
        };
      };
      programs.plywood = {
        # Pins gruvbox-light-hard, "Liberation Mono" for monospace, no
        # sansSerif, and no accent.
        stateFile = ./theme-state.json;
        appearance.accent = "purple";
        semantic.border = "base02";
        semantic.hues.purple = "base0F";
        targets.niri.enable = true;
        icons = {
          package = pkgs.papirus-icon-theme;
          dark = "Papirus-Dark";
          light = "Papirus";
        };
        cursor = {
          name = "Bibata-Modern-Classic";
          package = pkgs.bibata-cursors;
          size = 24;
        };
        opacity = {
          terminal = 0.9;
          popups = 0.8;
        };
        fonts = {
          monospace = {
            name = "DejaVu Sans Mono";
            package = pkgs.dejavu_fonts;
          };
          sansSerif = {
            name = "DejaVu Sans";
            package = pkgs.dejavu_fonts;
          };
          emoji = {
            name = "Noto Color Emoji";
            package = pkgs.noto-fonts-color-emoji;
          };
          sizes.terminal = 13;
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
  disabled = evalHome [ { programs.plywood.enable = lib.mkForce false; } ];
  # No state file: Stylix gets the declared scheme and supplies the palette.
  declared = evalHome [
    stylix.homeModules.stylix
    {
      stylix.enable = true;
      stylix.enableReleaseChecks = false;
      # A Base24 key on a Base16 scheme falls back to base08, as in plywood-core.
      programs.plywood.semantic.hues.red = "base12";
    }
  ];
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
  live = evalHome [
    {
      programs.plywood = {
        opacity.terminal = 0.85;
        targets.gtk.colors.enable = true;
        targets.qt.enable = true;
        icons = {
          package = pkgs.papirus-icon-theme;
          dark = "Papirus-Dark";
          light = "Papirus";
        };
        targets.custom.foot = {
          output = "foot.ini";
          template = ''
            [colors]
            background={{background-hex}}
          '';
          reload = [ "true" ];
        };
      };
    }
  ];

  flatpak = evalHome [
    {
      programs.plywood.targets.gtk = {
        colors.enable = true;
        flatpak.enable = true;
      };
    }
  ];
  flatpakStyled = evalHome [
    stylix.homeModules.stylix
    {
      stylix.enable = true;
      stylix.enableReleaseChecks = false;
      programs.plywood.targets.gtk = {
        colors.enable = true;
        flatpak.enable = true;
      };
    }
  ];
  flatpakOverrides = config: config.xdg.dataFile."flatpak/overrides/global".text;

  manifest = config: config.xdg.configFile."plywood/manifest.json".source;
  activation = config: config.home.activation.plywood.data;

  expectations = {
    "kitty includes the rendered file" =
      lib.hasInfix "include /home/test/.cache/plywood/rendered/kitty.conf" plain.programs.kitty.extraConfig;
    "btop uses the plywood theme" = plain.programs.btop.settings.color_theme == "plywood";
    "activation resets" = lib.hasInfix " reset; then" (activation plain);
    "autoPin activation applies" = lib.hasInfix " apply; then" (activation autoPin);
    "disabled plywood adds no kitty include" =
      !lib.hasInfix "plywood/rendered" disabled.programs.kitty.extraConfig;
    "disabled plywood emits no manifest" = !(disabled.xdg.configFile ? "plywood/manifest.json");
    "standalone applies at login" = plain.systemd.user.services ? plywood-login;
    "NixOS module skips the login service" = !(submodule.systemd.user.services ? plywood-login);
    "stylix is off without its module" = !plain.programs.plywood.stylix.enable;
    "stylix gets the pinned polarity" = styled.stylix.polarity == "light";
    "stylix gets the pinned scheme" = styled.stylix.base16Scheme.slug == "gruvbox-light-hard";
    "stylix kitty colors are off" = !styled.stylix.targets.kitty.colors.enable;
    "stylix btop colors are off" = !styled.stylix.targets.btop.colors.enable;
    "obsidian enables plywood once in selected Home Manager vaults" =
      let
        selected = evalHome [
          {
            programs.obsidian = {
              enable = true;
              package = null;
              vaults = {
                New = { };
                Existing.settings.appearance.enabledCssSnippets = [
                  "other"
                  "plywood"
                ];
                Skipped = { };
              };
            };
            programs.plywood.targets.obsidian.vaults = [
              "New"
              "Existing"
              "External"
            ];
          }
        ];
        inherit (selected.programs.obsidian) vaults;
      in
      vaults.New.settings.appearance.enabledCssSnippets == [ "plywood" ]
      &&
        vaults.Existing.settings.appearance.enabledCssSnippets == [
          "other"
          "plywood"
        ]
      && !(selected.home.file ? "Skipped/.obsidian/appearance.json")
      && !(selected.home.file ? "External/.obsidian/appearance.json");
    "obsidian links and reloads only enabled vaults" =
      let
        notes = "Documents/My Notes/.obsidian/snippets/plywood.css";
        work = "Work/.obsidian/snippets/plywood.css";
      in
      !plain.programs.plywood.targets.obsidian.enable
      && !styled.stylix.targets.obsidian.colors.enable
      && styled.home.file ? "${notes}"
      && styled.home.file ? "${work}"
      && !(styled.home.file ? "Archive/.obsidian/snippets/plywood.css")
      && lib.any (
        t:
        t.name == "obsidian"
        &&
          t.reload == [
            "touch"
            "-ch"
            "--"
            "/home/test/${notes}"
            "/home/test/${work}"
          ]
      ) styled.programs.plywood.internal.targets;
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
    "the emoji font is installed" = lib.elem pkgs.noto-fonts-color-emoji styled.home.packages;
    "fontconfig defaults to the pinned fonts" =
      lib.head styled.fonts.fontconfig.defaultFonts.monospace == "Liberation Mono"
      && lib.head styled.fonts.fontconfig.defaultFonts.emoji == "Noto Color Emoji";
    "stylix fills the families plywood leaves out" = styled.stylix.targets.fontconfig.enable;
    "stylix gets the emoji font" = styled.stylix.fonts.emoji.name == "Noto Color Emoji";
    "stylix gets the sizes" =
      styled.stylix.fonts.sizes.terminal == 13 && styled.stylix.fonts.sizes.applications == 12;
    "pinned fonts are exposed" =
      styled.lib.plywood.fonts.monospace.package == pkgs.liberation_ttf
      && styled.lib.plywood.fonts.sizes.terminal == 13;
    "stylix gets the icons" = styled.stylix.icons.enable && styled.stylix.icons.dark == "Papirus-Dark";
    "gtk uses the pinned polarity's icons" = styled.gtk.iconTheme.name == "Papirus";
    "qt uses the declared polarity's icons" =
      live.qt.qt6ctSettings.Appearance.icon_theme == "Papirus-Dark";
    "no icons, no gtk-icons target" =
      !(lib.any (t: t.name == "gtk-icons") plain.programs.plywood.internal.targets);
    "stylix gets the cursor" = styled.stylix.cursor.name == "Bibata-Modern-Classic";
    "the cursor reaches GTK and X11" =
      styled.home.pointerCursor.gtk.enable
      && styled.home.pointerCursor.x11.enable
      && styled.gtk.cursorTheme.name == "Bibata-Modern-Classic";
    "the cursor sets the session variables" =
      styled.home.sessionVariables.XCURSOR_THEME == "Bibata-Modern-Classic"
      && styled.home.sessionVariables.XCURSOR_SIZE == 24;
    "no cursor, no pointer cursor" = !plain.home.pointerCursor.enable;
    "stylix gets the opacity" = styled.stylix.opacity.popups == 0.8;
    "kitty gets the terminal opacity" =
      styled.programs.kitty.settings.background_opacity == toString 0.9;
    "kitty gets the opacity without stylix" =
      live.programs.kitty.settings.background_opacity == toString 0.85;
    "btop drops its background without stylix" = !live.programs.btop.settings.theme_background;
    "opaque terminals keep their settings" =
      !(plain.programs.kitty.settings ? background_opacity)
      && !(plain.programs.btop.settings ? theme_background);
    "niri without a cursor stays built-in" =
      let
        niriPlain = evalHome [ { programs.plywood.targets.niri.enable = true; } ];
      in
      !(
        lib.head (lib.filter (t: t.name == "niri") niriPlain.programs.plywood.internal.targets) ? template
      );
    "fontconfig links the rendered file" =
      styled.xdg.configFile ? "fontconfig/conf.d/10-plywood-fonts.conf";
    "no fonts declared, no rendered fontconfig" =
      !(plain.xdg.configFile ? "fontconfig/conf.d/10-plywood-fonts.conf");
    "renderedDir is exposed" =
      plain.programs.plywood.renderedDir == "/home/test/.cache/plywood/rendered";
    "niri is opt-in" = !plain.programs.plywood.targets.niri.enable;
    "mpv follows programs.mpv" = !plain.programs.plywood.targets.mpv.enable;
    "mpv includes the rendered config" =
      let
        mpv = evalHome [ { programs.mpv.enable = true; } ];
      in
      lib.elem "/home/test/.cache/plywood/rendered/mpv.conf" mpv.programs.mpv.includes;
    "gtksourceview installs the plywood style" =
      plain.xdg.dataFile."gtksourceview-4/styles/plywood.xml".source != null;
    "blender is on, as in Stylix" = plain.programs.plywood.targets.blender.enable;
    "prism follows programs.prismlauncher" = !plain.programs.plywood.targets.prismlauncher.enable;
    "prism selects the plywood theme" =
      let
        prism = evalHome [
          {
            programs.prismlauncher = {
              enable = true;
              package = null;
            };
          }
        ];
      in
      prism.programs.prismlauncher.settings.ApplicationTheme == "plywood"
      && prism.xdg.dataFile."PrismLauncher/themes/plywood/theme.json".source != null;
    "spicetify follows programs.spicetify and pins its theme" =
      let
        spotify =
          (evalHome [
            {
              # Stands in for spicetify-nix, which is not in Home Manager.
              options.programs.spicetify = {
                enable = lib.mkEnableOption "Spicetify";
                theme = lib.mkOption { type = lib.types.attrsOf lib.types.anything; };
                colorScheme = lib.mkOption { type = lib.types.str; };
              };
              config.programs.spicetify.enable = true;
            }
          ]).programs.spicetify;
        ini = builtins.readFile "${spotify.theme.src}/color.ini";
      in
      !plain.programs.plywood.targets.spicetify.enable
      && spotify.theme.name == "plywood"
      && spotify.colorScheme == "base"
      && lib.hasPrefix "[base]\n" ini
      && lib.hasInfix "equalizer = b8bb26\n" ini;
    "sonora follows programs.sonora and selects plywood" =
      let
        sonora = evalHome [
          {
            # Stands in for Sonora's own Home Manager module.
            options.programs.sonora = {
              enable = lib.mkEnableOption "Sonora";
              settings = lib.mkOption {
                type = lib.types.attrsOf lib.types.anything;
                default = { };
              };
            };
            config.programs.sonora.enable = true;
          }
        ];
      in
      !plain.programs.plywood.targets.sonora.enable
      && lib.any (
        t: t.name == "sonora" && lib.last t.reload == "${sonora.programs.plywood.renderedDir}/sonora.json"
      ) sonora.programs.plywood.internal.targets
      && lib.elem "sonora.json" sonora.programs.plywood.internal.recordOutputs
      && sonora.programs.sonora.settings.appearance.theme == "plywood";
    "niri layout replaces stylix.kdl" =
      lib.any (t: t.name == "niri-layout")
        (evalHome [
          { programs.plywood.targets.niri.enable = true; }
        ]).programs.plywood.internal.targets;
    "zed uses the Plywood theme" = plain.programs.zed-editor.userSettings.theme == "Plywood";
    "zed theme links out of the store" = plain.xdg.configFile."zed/themes/plywood.json".source != null;
    "stylix zed colors are off" = !styled.stylix.targets.zed.colors.enable;
    "kitty gets the terminal font size" = plain.programs.kitty.settings.font_size == "12";
    "terminal targets stay off until the program is on" =
      !plain.programs.plywood.targets.bat.enable && !plain.programs.plywood.targets.yazi.enable;
    "bat, fzf, nushell, and yazi join the manifest" =
      let
        terminal = evalHome [
          {
            programs.bat.enable = true;
            programs.fzf.enable = true;
            programs.nushell.enable = true;
            programs.nushell.loadSessionVariables = false;
            programs.yazi.enable = true;
            programs.yazi.shellWrapperName = "yy";
          }
        ];
        names = map (target: target.name) terminal.programs.plywood.internal.targets;
      in
      lib.all (name: lib.elem name names) [
        "bat"
        "fzf"
        "nushell"
        "yazi"
      ]
      && terminal.programs.yazi.theme.indicator.current.bg == "#{{selection-hex}}";
    "zed gets the font sizes" =
      plain.programs.zed-editor.userSettings.buffer_font_size == 16.0
      && plain.programs.zed-editor.userSettings.ui_font_size == 16.0;
    "no fonts declared, no zed font families" =
      !(plain.programs.zed-editor.userSettings ? buffer_font_family);
    "zed gets the pinned font families" =
      styled.programs.zed-editor.userSettings.buffer_font_family == "Liberation Mono"
      && styled.programs.zed-editor.userSettings.ui_font_family == "DejaVu Sans";
    "screws is off without its module" = !plain.programs.plywood.targets.screws.enable;
    "semantic colors follow the pinned palette" = styled.lib.plywood.semantic.background == "#f9f5d7";
    "semantic remaps apply" = styled.lib.plywood.semantic.border == "#d5c4a1";
    "the declared accent fills a state without one" = styled.lib.plywood.semantic.accent == "#d65d0e";
    "declared scheme YAML supplies semantic colors" =
      plain.lib.plywood.semantic.accent == "#83a598"
      && plain.lib.plywood.semantic.background == "#1d2021";
    "Base24 remaps fall back on the declared scheme" =
      declared.lib.plywood.semantic.hues.red == "#fb4934";
    "semantic colors need a scheme" =
      !(builtins.tryEval
        (evalHome [
          {
            programs.plywood.appearance.dark = lib.mkForce null;
            programs.plywood.appearance.light = lib.mkForce null;
          }
        ]).lib.plywood.semantic.background
      ).success;
    "gtk follows sansSerif" =
      styled.programs.plywood.targets.gtk.enable && !plain.programs.plywood.targets.gtk.enable;
    "gtk colors are on" = plain.programs.plywood.targets.gtk.colors.enable;
    "activation rewrites dconf after home manager" =
      lib.elem "dconfSettings" live.home.activation.plywood.after
      && lib.hasInfix "rendered/gtk-scheme.txt" (activation live)
      && lib.all (output: lib.elem output live.programs.plywood.internal.recordOutputs) [
        "gtk-scheme.txt"
        "gtk-accent.txt"
        "gtk-icons.txt"
      ];
    "qt is opt-in for standalone home manager" = !plain.programs.plywood.targets.qt.enable;
    "qt is on under nixos, as in Stylix" = submodule.programs.plywood.targets.qt.enable;
    "xresources merges only with a display" =
      plain.programs.plywood.targets.xresources.enable
      && lib.hasInfix "rendered/xresources" plain.xresources.extraConfig;
    "daemon starts at login" = plain.systemd.user.services ? plywood;
    "gtk imports the rendered css" = lib.hasInfix "rendered/gtk.css" live.gtk.gtk3.extraCss;
    "flatpak follows gtk colors" = live.home.activation ? plywoodFlatpakTheme;
    "flatpak apps use the plywood theme" = lib.hasInfix "GTK_THEME=plywood" (flatpakOverrides flatpak);
    "flatpak apps read the theme and rendered dir" =
      lib.hasInfix "filesystems=/home/test/.themes/plywood:ro;/home/test/.cache/plywood/rendered:ro" (
        flatpakOverrides flatpak
      );
    "flatpak replaces Stylix's flatpak support" =
      !flatpakStyled.stylix.targets.gtk.flatpakSupport.enable
      && lib.hasInfix "GTK_THEME=plywood" (flatpakOverrides flatpakStyled);
    "flatpak builds on Stylix's GTK theme" = lib.hasInfix "adw-gtk3" flatpakStyled.gtk.theme.name;
    "qt selects the plywood palette" =
      live.qt.qt6ctSettings.Appearance.color_scheme_path
      == "/home/test/.config/qt6ct/colors/plywood.conf";
    "qt uses Fusion so the palette applies" = live.qt.style.name == "Fusion";
    "qt keeps the pinned Stylix fonts" =
      let
        qtStyled = evalHome [
          stylix.homeModules.stylix
          {
            stylix.enable = true;
            stylix.enableReleaseChecks = false;
            # Stylix's own icons. Plywood does not read them.
            stylix.icons = {
              enable = true;
              package = pkgs.papirus-icon-theme;
              dark = "Papirus-Dark";
              light = "Papirus";
            };
            programs.plywood = {
              stateFile = ./theme-state.json;
              targets.qt.enable = true;
              fonts = {
                monospace = {
                  name = "DejaVu Sans Mono";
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
      in
      qtStyled.qt.qt6ctSettings.Fonts.fixed
      == ''"Liberation Mono,${toString qtStyled.stylix.fonts.sizes.applications}"''
      && !(qtStyled.qt.qt6ctSettings.Appearance ? icon_theme);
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
  $plywood --manifest ${manifest styled} status | grep -q 'accent:   purple'
  grep -q '"semantic":{"hues":{"purple":"base0F"},"roles":{"border":"base02"}}' ${manifest styled}
  $plywood --manifest ${manifest styled} target list | grep -q 'dconf write /org/gnome/desktop/interface/font-name'
  $plywood --manifest ${manifest plain} target list | grep -q 'reload: touch -h /home/test/.config/zed/themes/plywood.json'
  $plywood --manifest ${manifest live} target list | grep -q 'foot'
  $plywood --manifest ${manifest live} target list | grep -q 'gtk-scheme'
  $plywood --manifest ${manifest live} target list | grep -q 'qt'
  # Render the styled config into a scratch home.
  sed "s|/home/test|$TMPDIR/home|g" ${manifest styled} > styled.json
  mkdir -p $TMPDIR/home/config/plywood
  $plywood --manifest styled.json reset
  test "$(readlink ${
    styled.home.file."Work/.obsidian/snippets/plywood.css".source
  })" = /home/test/.cache/plywood/rendered/obsidian.css
  ${lib.getExe pkgs.jq} -e '.enabledCssSnippets == ["existing", "plywood"]' ${
    styled.home.file."Work/.obsidian/appearance.json".source
  }
  ${lib.getExe pkgs.jq} -e '.enabledCssSnippets == ["plywood"] and .interfaceFontFamily == "DejaVu Sans"' ${
    styled.home.file."Documents/My Notes/.obsidian/appearance.json".source
  }
  obsidian=$TMPDIR/home/.cache/plywood/rendered/obsidian.css
  grep -qF 'color-scheme: light;' "$obsidian"
  grep -qF -- '--color-base-00: #f9f5d7;' "$obsidian"
  grep -qF -- '--color-accent: #d65d0e;' "$obsidian"
  grep -qF -- '--color-purple: #d65d0e;' "$obsidian"
  fc=$TMPDIR/home/.cache/plywood/rendered/fontconfig.conf
  ${lib.getExe' pkgs.libxml2 "xmllint"} --noout $fc
  grep -qF '<prefer><family>Liberation Mono</family></prefer>' $fc
  grep -qF '<family>sans-serif</family>' $fc
  ! grep -qF '<family>serif</family>' $fc
  grep -qF '"terminal":13' styled.json
  grep -qF '"icons":{"dark":"Papirus-Dark","light":"Papirus"}' styled.json
  [ "$(cat $TMPDIR/home/.cache/plywood/rendered/gtk-icons.txt)" = Papirus ]
  niri=$TMPDIR/home/.cache/plywood/rendered/niri.kdl
  grep -qF 'xcursor-theme "Bibata-Modern-Classic"' $niri
  grep -qF 'xcursor-size 24' $niri
  grep -qF 'active-color "#' $niri
  theme=$(grep -o '/nix/store/[^ ]*-plywood-gtk-theme' ${pkgs.writeText "flatpak-activation" flatpak.home.activation.plywoodFlatpakTheme.data})
  for css in gtk-3.0/gtk.css gtk-3.0/gtk-dark.css gtk-4.0/gtk.css gtk-4.0/gtk-dark.css; do
    tail -n1 $theme/$css | grep -qF '@import url("file:///home/test/.cache/plywood/rendered/gtk.css");'
  done
  [ ! -L $theme/gtk-4.0/gtk.css ]
  touch $out
''
