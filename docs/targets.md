# Target coverage

This checklist tracks the targets Plywood needs to replace Stylix in the
laptop configuration in `~/nixos`, plus requested future application support.

- `[x]` means the capability is implemented in Plywood.
- `[ ]` means the capability is missing or incomplete.
- A partially implemented target stays unchecked until all its listed
  capabilities are covered.
- Enablement in `~/nixos` is tracked separately from implementation here.
- User-level workarounds in `~/nixos` do not check off a built-in Plywood
  target.

Each new target needs rendering tests and verification of its reload behavior
on the real desktop. Static system targets use the pinned state at rebuild and
do not need runtime previews.

## Terminal and command-line applications

- [ ] **kitty**
  - [x] Palette through an included configuration file.
  - [x] Previewable monospace font family.
  - [ ] Terminal font size without Stylix.
  - [ ] Terminal opacity, or an explicitly owned static equivalent.
- [x] **btop** — palette, mutable theme link, and `SIGUSR2` reload.
- [ ] **Nushell** — shell and user-interface colors.
- [ ] **Starship** — prompt palette.
- [ ] **GitUI** — `theme.ron` palette and theme selection.
- [ ] **Yazi** — full theme, including the custom indicator colors from
      `~/nixos`.
- [ ] **LazyDocker** — active and inactive border colors.
- [ ] **bat** — Base16/Base24 theme generation and selection.
- [ ] **fzf** — color configuration for the supported shell integrations.
- [ ] **OpenCode** — an OpenCode 2 theme, theme selection, and a verified
      runtime update path. The existing Stylix OpenCode 1 `tui.theme` integration
      is not sufficient.

## Editors and development environments

- [ ] **Zed**
  - [x] Theme JSON and theme-folder reload.
  - [ ] Buffer and UI font families without Stylix.
  - [ ] Buffer and UI font sizes without Stylix.
- [ ] **Neovim**
  - [ ] Replace the wrapped configuration's static `stylixColors` input.
  - [ ] Deliver the active palette at runtime.
  - [ ] Define and verify a safe reload strategy.
- [ ] **T3 Code**
  - [ ] Environment theme JSON and polarity.
  - [ ] Derived color blends used by the current custom theme.
  - [ ] Copy the theme into `~/.t3/userdata/themes` without relying on a
        Home Manager activation script.
  - [ ] Select the Plywood theme and verify how running clients pick it up.

## Desktop and window management

- [ ] **niri**
  - [x] Focus-ring and border colors through an included KDL file.
  - [ ] Own the layout defaults currently supplied by `stylix.kdl`.
  - [ ] Apply the configured cursor without Stylix.
- [ ] **GTK**
  - [x] GTK 3 and GTK 4 CSS colors.
  - [x] Portal color-scheme updates.
  - [x] Libadwaita named accent updates.
  - [x] UI font updates through dconf.
  - [ ] GTK 2 settings.
  - [ ] Own the `adw-gtk3` base theme and theme selection.
  - [ ] Cursor and icon-theme integration without Stylix.
  - [x] Flatpak theme installation and sandbox overrides.
- [ ] **Qt**
  - [x] qt6ct palette rendering.
  - [ ] qt5ct palette rendering.
  - [ ] Kvantum palette support, or an explicitly accepted Fusion-based
        replacement.
  - [ ] Font families and sizes without reading them from Stylix.
  - [ ] Polarity-dependent icon theme without reading it from Stylix.
  - [ ] Verify Qt 5 and Qt 6 application behavior on the real desktop.
- [ ] **X11 / Xresources**
  - [ ] Colors and font settings in `~/.Xresources`.
  - [ ] X cursor theme and size.
  - [ ] Merge changes into the running X resource database when applicable.

## Graphical applications

- [ ] **mpv** — colors, fonts, and configuration-file delivery.
- [ ] **Blender** — interface theme XML, font settings, and selection of the
      Plywood theme.
- [ ] **Spicetify** — Spotify color scheme and application/reload behavior.
- [ ] **Helium / Chromium browsers**
  - [ ] Chromium-compatible browser theme generation.
  - [ ] Theme installation and selection for Helium.
  - [ ] Dark/light polarity behavior.
  - [ ] Verify whether a running browser needs a restart or reload.
- [ ] **Vencord** — Discord theme CSS and runtime reload behavior. Keep this
      target if Vencord is used; plain Discord alone does not consume it.
- [ ] **Prism Launcher** — widget palette, console colors, font settings, and
      theme selection.
- [ ] **GtkSourceView** — style XML for applications that consume
      GtkSourceView themes, including the relevant major-version directories.

## Static NixOS targets

These targets follow the pinned theme at rebuild. They cannot preview runtime
changes directly.

- [ ] **Linux console** — console palette from the pinned state.
- [ ] **Limine**
  - [ ] Normal and bright terminal palettes.
  - [ ] Background, foreground, bright variants, and backdrop.
  - [ ] Branding and help colors currently customized in `~/nixos`.

## Shared theming capabilities

These are cross-target requirements rather than single application templates.

- [ ] **Fonts and fontconfig**
  - [ ] Install declared and candidate fonts without Stylix.
  - [ ] Install system fonts needed by NixOS targets.
  - [ ] Configure monospace, sans-serif, serif, and emoji fontconfig defaults.
  - [ ] Include Noto Color Emoji.
  - [ ] Preserve application, terminal, desktop, and popup font sizes.
  - [ ] Expose resolved pinned fonts to NixOS and Home Manager integrations.
- [ ] **Cursor**
  - [ ] Bibata cursor package, name, and size.
  - [ ] GTK, X11, and niri propagation.
  - [ ] `XCURSOR_SIZE` and related session environment.
- [ ] **Icons**
  - [ ] Papirus dark and light variants.
  - [ ] Polarity-dependent GTK and Qt selection.
- [ ] **Opacity**
  - [ ] Terminal opacity.
  - [ ] Popup opacity.
  - [ ] Application and desktop opacity where targets consume them.
  - [ ] Keep opacity static in application configuration when runtime
        switching is not useful.

## Existing utility targets

- [x] **Screws** — Plywood theme JSON and `screws ctl theme reload`.
- [x] **palette-json** — rendered Base16/Base24 palette JSON.

## Migration prerequisites

- [ ] Resolve declared scheme YAML for Nix-level semantic colors when
      `stateFile` is null, without using Stylix's palette.
- [ ] Remove target implementations' reads from `config.stylix` and
      `config.lib.stylix`.
- [ ] Move shared cursor, icon, font, opacity, and Flatpak settings out of the
      Stylix modules in `~/nixos`.
- [ ] Verify all required targets together in a rebuild and a real desktop
      session.
- [ ] Remove the Stylix module imports and input only after the required
      targets above are complete.

No dedicated targets are currently needed for Plymouth or GRUB: Plymouth is
disabled and the laptop uses Limine. Applications without a specific theme
integration can continue to follow the GTK or Qt targets.
