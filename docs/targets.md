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

- [x] **kitty**
  - [x] Palette through an included configuration file.
  - [x] Previewable monospace font family.
  - [x] Terminal font size without Stylix.
  - [x] Terminal opacity, or an explicitly owned static equivalent.
- [x] **btop** — palette, mutable theme link, and `SIGUSR2` reload.
- [x] **Nushell** — shell and user-interface colors.
- [x] **Starship** — prompt palette.
- [x] **GitUI** — `theme.ron` palette and theme selection.
- [x] **Yazi** — full theme, including the custom indicator colors from
      `~/nixos`.
- [x] **LazyDocker** — active and inactive border colors.
- [x] **bat** — Base16/Base24 theme generation and selection.
- [x] **fzf** — color configuration for the supported shell integrations.
- [x] **OpenCode** — an OpenCode 2 theme, theme selection, and a verified
      runtime update path. The existing Stylix OpenCode 1 `tui.theme` integration
      is not sufficient.

## Editors and development environments

- [x] **Zed**
  - [x] Theme JSON and theme-folder reload.
  - [x] Buffer and UI font families without Stylix.
  - [x] Buffer and UI font sizes without Stylix.
- [x] **Neovim**
  - [x] Replace the wrapped configuration's static `stylixColors` input.
        A new Neovim reads `neovim.json`. Live confirmation is part of the
        live pass.
  - [x] Deliver the active palette at runtime.
  - [x] Define a safe reload strategy. Verification is part of the live pass.
- [x] **T3 Code**
  - [x] Environment theme JSON and polarity.
  - [x] Derived color blends used by the current custom theme.
  - [x] Copy the theme into `~/.t3/userdata/themes` without relying on a
        Home Manager activation script.
  - [x] Select the Plywood theme. Connected clients follow `t3 theme set`.

## Desktop and window management

- [x] **niri**
  - [x] Focus-ring and border colors through an included KDL file.
  - [x] Own the layout defaults currently supplied by `stylix.kdl`.
  - [x] Apply the configured cursor without Stylix.
- [x] **GTK**
  - [x] GTK 3 and GTK 4 CSS colors.
  - [x] Portal color-scheme updates.
  - [x] Libadwaita named accent updates.
  - [x] UI font updates through dconf.
  - [x] GTK 2 settings.
  - [x] Own the `adw-gtk3` base theme and theme selection.
  - [x] Cursor and icon-theme integration without Stylix.
  - [x] Flatpak theme installation and sandbox overrides.
- [ ] **Qt**
  - [x] qt6ct palette rendering.
  - [x] qt5ct palette rendering.
  - [x] Kvantum palette support, or an explicitly accepted Fusion-based
        replacement.
  - [x] Font families and sizes without reading them from Stylix.
  - [x] Polarity-dependent icon theme without reading it from Stylix.
  - [ ] Verify Qt 5 and Qt 6 application behavior on the real desktop.
- [x] **X11 / Xresources**
  - [x] Colors and font settings in `~/.Xresources`.
  - [x] X cursor theme and size.
  - [x] Merge changes into the running X resource database when applicable.

## Graphical applications

- [x] **mpv** — colors, fonts, and configuration-file delivery.
- [x] **Blender** — interface theme XML, font settings, and selection of the
      Plywood theme.
- [x] **Spicetify** — Spotify color scheme and application/reload behavior.
      `spicetify apply` restarts Spotify; that is the reload.
- [x] **Chromium** — no target. Both ways were tried and dropped. The
      `BrowserThemeColor` policy seeds one color, and Chromium derives its own
      palette from it. A theme extension sets exact frame, toolbar, and tab
      colors, but the side panel, menus, and popups use Chromium's system
      palette, which extensions cannot set. In Helium, any custom theme also
      turns off Helium's own tab and toolbar colors. Use the browser's color
      picker instead (in Helium, the Neutral variant).
- [x] **Vencord** — not used. Plain Discord does not consume a theme file, so
      there is no target.
- [x] **Prism Launcher** — widget palette, console colors, font settings, and
      theme selection.
- [x] **GtkSourceView** — style XML for applications that consume
      GtkSourceView themes, including the relevant major-version directories.

## Static NixOS targets

These targets follow the pinned theme at rebuild. They cannot preview runtime
changes directly.

- [x] **Linux console** — console palette from the pinned state.
- [x] **Limine**
  - [x] Normal and bright terminal palettes.
  - [x] Background, foreground, bright variants, and backdrop.
  - [x] Branding and help colors currently customized in `~/nixos`.

## Shared theming capabilities

These are cross-target requirements rather than single application templates.

- [x] **Fonts and fontconfig**
  - [x] Install declared and candidate fonts without Stylix.
  - [x] Install system fonts needed by NixOS targets.
  - [x] Configure monospace, sans-serif, serif, and emoji fontconfig defaults.
  - [x] Include Noto Color Emoji.
  - [x] Preserve application, terminal, desktop, and popup font sizes.
  - [x] Expose resolved pinned fonts to NixOS and Home Manager integrations.
- [x] **Cursor**
  - [x] Bibata cursor package, name, and size.
  - [x] GTK, X11, and niri propagation.
  - [x] `XCURSOR_SIZE` and related session environment.
- [x] **Icons**
  - [x] Papirus dark and light variants.
  - [x] Polarity-dependent GTK and Qt selection.
- [x] **Opacity**
  - [x] Terminal opacity.
  - [x] Popup opacity.
  - [x] Application and desktop opacity where targets consume them.
  - [x] Keep opacity static in application configuration when runtime
        switching is not useful.

## Existing utility targets

- [x] **Screws** — Plywood theme JSON and `screws ctl theme reload`.
- [x] **palette-json** — rendered Base16/Base24 palette JSON.

## Migration prerequisites

- [x] Resolve declared scheme YAML for Nix-level semantic colors when
      `stateFile` is null, without using Stylix's palette.
- [x] Remove target implementations' reads from `config.stylix` and
      `config.lib.stylix`.
- [x] Move shared cursor, icon, font, opacity, and Flatpak settings out of the
      Stylix modules in `~/nixos`. Those modules now only enable Stylix.
- [ ] Verify all required targets together in a rebuild and a real desktop
      session.
- [x] Remove the Stylix module imports and input only after the required
      targets above are complete. Done in `~/nixos`, not committed.

No dedicated targets are currently needed for Plymouth or GRUB: Plymouth is
disabled and the laptop uses Limine. Applications without a specific theme
integration can continue to follow the GTK or Qt targets.
