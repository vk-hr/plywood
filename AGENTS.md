# AGENTS.md

## Purpose

Plywood adds runtime theme switching to a Stylix-based NixOS and Home
Manager setup. Each generation pins a theme state. At runtime, the CLI and
other apps preview other themes without a rebuild. When the user likes one,
`plywood pin` writes it to the config repo, and the next rebuild pins it in
the new generation and feeds it to Stylix. Plywood renders per-app
templates into `~/.cache/plywood/rendered/` and runs live-reload actions.
Home Manager wires the mutable include hooks once.

Stylix is the base for now. Static targets stay on Stylix. Long term, Plywood
may change how target colors are applied, but do not reimplement Stylix
targets unless asked.

Schemes come from the `tinted-theming/schemes` gallery, as in Stylix. The
nixpkgs `base16-schemes` package ships only the Base16 set
(`share/themes/*.yaml`). Base24 schemes need the upstream repo.

`docs/concept.md` is the product source of truth. Read it before any design
work. Do not edit it unless asked.

Status: prototype. `apply`, `polarity`, `font`, `accent`, `wallpaper`, `pin`,
`reset`, `status`, `scheme list`, `target list`, `daemon`, and `ipc` work.
Built-in templates: kitty, kitty-font, btop, gtk, gtk-scheme, gtk-accent,
gtk-font, gtk-icons, gtk2, gtksourceview, qt, niri, niri-layout, zed, bat,
fzf, nushell, gitui, opencode, t3code, neovim, xresources, mpv, spicetify,
prismlauncher, blender, chromium, screws, and palette-json. Home Manager
also builds starship, yazi, lazydocker, and fontconfig templates in Nix.
The NixOS module sets the console and Limine from the pinned palette.
Stylix is optional: Plywood feeds it when it is imported.

## Repo layout

```
Cargo.toml              workspace root (shared deps, lints, metadata)
crates/plywood-core/    library: domain model and engine
  src/scheme.rs         tinted-theming YAML, Base16/Base24 palette, polarity
  src/manifest.rs       manifest.json from the Home Manager module
  src/state.rs          theme state schema: preview, repo file, pinned copy
  src/fonts.rs          font roles (monospace, sansSerif, serif)
  src/semantic.rs       semantic colors: roles, hues, accent, remaps
  src/engine.rs         apply pipeline (scheme -> state -> render -> reload), pin
  src/render.rs         Mustache variable subset, tinted-theming variables
  src/target.rs         built-in runtime target registry and target resolution
  src/reload.rs         non-blocking reload commands
  src/daemon.rs         Unix-socket state owner and subscriber fanout
  src/ipc.rs            newline-delimited JSON client protocol
crates/plywood/         binary `plywood`: every layer is a subcommand
targets/                per-app Nix wiring and Mustache templates
  <name>/hm.nix         Home Manager options, manifest entries, and app wiring
  <name>/nixos.nix      optional NixOS wiring; imported when present
flake.nix               packages, apps, overlay, homeManagerModules, lib,
                        devShell, checks, formatter
nix/package.nix         rustPlatform.buildRustPackage derivation
nix/autoload.nix        imports targets/<name>/{hm,nixos}.nix
nix/common.nix          options and pinned-theme logic shared by both modules
nix/home-module.nix     Home Manager module `programs.plywood`
nix/nixos-module.nix    NixOS module `programs.plywood` (system-level Stylix)
nix/lib.nix             state file -> Stylix settings (flake output `lib`)
nix/tests/              module eval checks and their pinned-state fixture
docs/concept.md         product concept
```

The `home-manager` and `stylix` flake inputs exist only for checks.

## CLI

One binary exposes every layer:

```
plywood [--manifest PATH] apply [SCHEME]      # preview; slug or .yaml path; none = re-apply
plywood polarity toggle | set <dark|light>    # preview
plywood font list                             # declared fonts and candidates
plywood font set <monospace|sansSerif|serif> <NAME>   # preview
plywood accent set <red|orange|yellow|green|cyan|blue|purple|brown>   # preview
plywood wallpaper set <PATH> | clear          # preview; stores the path, no extraction
plywood pin                                   # write the state on screen to statePath
plywood reset                                 # drop the preview, apply the pinned state
plywood status [--json]
plywood scheme list
plywood target list
plywood daemon                                # own theme changes and notify subscribers
plywood ipc send <JSON> | subscribe           # raw protocol; needs a running daemon
```

The manifest defaults to `$XDG_CONFIG_HOME/plywood/manifest.json`, or
`$PLYWOOD_MANIFEST`. Theme-changing commands go through the daemon when
its socket accepts a connection, and run the engine directly otherwise.
The socket is `$XDG_RUNTIME_DIR/plywood/daemon.sock`, or `$PLYWOOD_SOCKET`.

## Manifest (contract with the Home Manager module)

```json
{
  "version": 1,
  "statePath": "/home/me/nixos-config/plywood/theme-state.json",
  "pinnedState": "/nix/store/...-theme-state.json",
  "previewPath": "/home/me/.local/state/plywood/preview.json",
  "autoPin": false,
  "renderedDir": "/home/me/.cache/plywood/rendered",
  "schemeDirs": ["/nix/store/...-base16-schemes/share/themes"],
  "appearance": {
    "polarity": "dark",
    "dark": "gruvbox-dark-hard",
    "light": "gruvbox-light-hard",
    "accent": "blue"
  },
  "semantic": { "roles": { "border": "base02" }, "hues": { "red": "base12" } },
  "fonts": {
    "monospace": "JetBrainsMono Nerd Font",
    "sansSerif": "Inter",
    "candidates": ["JetBrainsMono Nerd Font", "Inter", "Iosevka"],
    "sizes": { "applications": 12, "terminal": 12, "desktop": 10, "popups": 10 }
  },
  "icons": { "dark": "Papirus-Dark", "light": "Papirus" },
  "targets": [
    { "name": "kitty" },
    { "name": "btop", "output": "btop.theme" },
    {
      "name": "custom",
      "template": "/path/to/custom.mustache",
      "reload": ["pkill", "-USR1", "foo"]
    }
  ]
}
```

- Relative paths resolve against the manifest's directory.
- `statePath` is the repo state file. `pinnedState` is the generation's
  store copy of it. Without `pinnedState`, the declared `appearance` is
  pinned.
- `previewPath` defaults to `$XDG_STATE_HOME/plywood/preview.json`.
- `autoPin` (default `false`) writes every applied state to `statePath` too.
- `appearance` must name a scheme for its `polarity`. `polarity toggle`/`set`
  switch to the declared scheme for the other polarity. `polarity set` to
  the current polarity keeps a scheme chosen at runtime.
- `appearance.accent` (default `blue`) is the declared accent hue.
- `semantic` remaps roles and hues to palette keys (`base00`..`base17`),
  for every scheme. Unknown roles or keys fail at load. `accent` is not a
  role here; it is a hue.
- `fonts` declares a font per role. Only declared roles are themed, and
  `font set` refuses other roles. `candidates` lists installed fonts a
  preview may pick; declared fonts count too. Font names must not have
  surrounding spaces, single quotes, backslashes, `&`, `<`, `>`, or control
  characters (`gtk-font` quotes them for dconf, `fontconfig` writes XML).
  `sizes` (`applications`, `terminal`, `desktop`, `popups`, as in Stylix)
  are template variables; previews keep them.
- `icons` (optional) names the icon theme for each polarity. The
  `icon-theme` variable holds the one for the polarity on screen. Names
  follow the font name rules, except that `&`, `<`, and `>` are allowed.
- `renderedDir` defaults to `$XDG_CACHE_HOME/plywood/rendered`.
- A target `name` selects a built-in unless `template` is set. `output` is
  relative to `renderedDir` and must not contain `..`. Omit `reload` for the
  built-in default; `[]` disables it.
- Config errors fail at load: unknown target names, unsafe or empty outputs,
  and duplicate names or outputs. Runtime render or reload failures affect
  only their own target.
- A newer `version` is reported before any unknown-field error.

## Theme state

The generation pins the theme. Runtime changes are previews.

- **Pinned state:** `pinnedState`, or the declared `appearance` when it is
  unset. Read-only. The Home Manager module copies `stateFile` into the
  store and reads it with `lib.importJSON` to set `stylix.base16Scheme` and
  `stylix.polarity`.
- **Fonts:** a state's fonts cover exactly the declared roles. Loading a
  pinned or preview state drops roles no longer declared, and uses the
  declared font for new roles and for fonts no longer declared or a
  candidate. `font set` keeps the scheme, and scheme or polarity changes
  keep the fonts.
- **Accent:** a hue (`red`..`brown`). A state without one (written before
  accents existed) gets the declared accent on load. `accent set` keeps
  the scheme, and scheme or polarity changes keep the accent.
- **Wallpaper:** an absolute path, or null. `wallpaper set` stores it.
  Scheme and polarity changes keep it. Plywood does not extract a palette
  from the image.
- **Preview:** `apply`, `polarity`, `font set`, `accent set`, and
  `wallpaper` write `previewPath`. The
  screen shows the preview if there is one, else the pinned state. An
  apply that lands on the pinned state removes the preview. `reset` drops
  it.
- **Activation:** the Home Manager module runs `plywood reset` at switch
  and boot, so the generation decides the theme after both. With
  `autoPin`, it runs bare `plywood apply` instead: an unbuilt preview then
  survives a reboot, and a rebuild drops it once it equals the new pinned
  state. An explicit `reset` with `autoPin` writes the pinned state back to
  `statePath`, so a discarded preview is never pinned.
- **Repo state file:** `statePath`, in the user's config repo. Only `pin`
  writes it, or every apply when `autoPin` is on. An unchanged state leaves
  the file untouched. The user must `git add` it once, because flakes ignore
  untracked files.
- Plywood is the only writer of the preview and the repo state file. Other
  apps (Screws, keybinds, scripts) go through the `plywood` CLI or, later,
  IPC.
- Plywood never creates the repo state file's folder. A missing folder
  means a missing or unmounted checkout, so `pin` fails, and with `autoPin`
  the apply fails before rendering anything. Previews do not need the repo.
  Users commit a `.gitkeep` there until the first pin (README).
- State is written before targets render, so a failed write changes no
  rendered file.
- If the preview is unreadable, bare `plywood apply` fails. Other requests
  warn and replace it, and `reset` removes it.
- Schema (`version` 1, camelCase keys, `deny_unknown_fields`):

```json
{
  "version": 1,
  "scheme": "gruvbox-dark-hard",
  "name": "Gruvbox dark, hard",
  "author": "Dawid Kurek ...",
  "system": "base16",
  "polarity": "dark",
  "palette": { "base00": "1d2021", "...": "...", "base0F": "d65d0e" },
  "wallpaper": null,
  "fonts": { "monospace": "JetBrainsMono Nerd Font", "sansSerif": "Inter" }
}
```

- `polarity` is `dark` or `light`. Palette keys follow the tinted-theming
  spec (`base0A`, uppercase hex digit). Values are bare lowercase hex. Base24
  adds `base10`..`base17`.
- `accent` is a hue name. Semantic colors are derived at render time, not
  stored.
- `wallpaper` is an absolute path or null. It is not a palette source.
- IPC is newline-delimited JSON on a Unix socket. A request is
  `{"id":1,"manifest":"/path","method":"apply","scheme":"slug"}`. Methods:
  `apply`, `polarity` (`action` `toggle` or `set`), `font`, `accent`,
  `wallpaper`, `pin`, `reset`, `subscribe`, `shutdown`. A reply is
  `{"id":1,"ok":true,"result":{...}}`. Subscribers then get
  `{"event":"changed","scheme":"...","polarity":"dark","accent":"blue","source":"preview"}`.
- `fonts` is omitted when no role is set, and unset roles are omitted, so
  states without fonts keep the earlier format. Fonts are family names
  only; sizes stay in Nix.

## Home Manager module

`programs.plywood` (`nix/home-module.nix`, flake output
`homeManagerModules.default`):

- `appearance.{polarity,dark,light}`, `statePath` (absolute string),
  `stateFile` (flake path, null until the first pin), `autoPin`,
  `schemeDirs` (default `${pkgs.base16-schemes}/share/themes`),
  `targets.<name>.enable` for every target. As in Stylix's `autoEnable`,
  a target follows its program's Home Manager `enable` where one exists
  (kitty, btop, zed-editor, screws, bat, fzf, nushell, starship, gitui,
  yazi, lazydocker, opencode, mpv, prismlauncher). `chromium` is on when
  Chromium, Brave, Vivaldi, or Helium is enabled. `spicetify` is on when
  its module is imported (it sets `programs.spicetify`). `cursor`,
  `icons`, `fontconfig`, `gtksourceview`, `blender`, and `xresources`
  default to true; `gtk` to whether `fonts.sansSerif` is set, with
  `gtk.colors.enable` true and `gtk.flatpak.enable` following it; `qt` to
  `submoduleSupport.enable` (Stylix's `nixosConfig != null`). `niri`,
  `neovim`, and `t3code` are opt-in: the first two need the user's config
  to read the rendered file, and T3 Code has no Home Manager module. Also
  `targets.custom.<name>`
  (`{ template, output, reload }`), `daemon.enable` (default: true), and
  `stylix.enable` (default: whether the Stylix module is imported).
  `renderedDir` is read-only, for includes and other modules.
- `fonts.{monospace,sansSerif,serif}` (`{ name, package }`, null when not
  themed), `fonts.emoji` (the same; static, not in the state),
  `fonts.candidates` (list of the same), and
  `fonts.sizes.{applications,terminal,desktop,popups}` (default 12, 12,
  10, 10, as in Stylix). All declared fonts, candidates, and the emoji
  font are installed, with `fonts.fontconfig.enable`.
- `cursor` (`{ name, package, size }`, null by default) is static, like
  `fonts.emoji`. Plywood sets `stylix.cursor` from it at normal priority, so
  users remove their own. The `cursor` target (`targets.cursor.enable`,
  default true, both modules) sets `home.pointerCursor` with `gtk.enable`
  and `x11.enable` as defaults, so Stylix's equal definitions win when
  imported. Home Manager then sets `XCURSOR_THEME`, `XCURSOR_SIZE`, and
  `XCURSOR_PATH`. The NixOS side installs the package and sets
  `XCURSOR_THEME` and `XCURSOR_SIZE` as defaults. With the niri target on,
  the cursor is appended to the niri template, so that target uses a
  Nix-built template instead of the built-in one.
- `icons` (`{ package, dark, light }`, null by default). Plywood sets
  `stylix.icons` from it, so users remove their own. The `icons` target
  (`targets.icons.enable`, default true) installs the package, sets
  `gtk.enable` and `gtk.iconTheme` (the pinned polarity's theme) as
  defaults, and adds the
  `gtk-icons` target, which writes dconf's `icon-theme` on every polarity
  change. With the Qt target, `qt6ct.conf` gets the pinned polarity's
  theme, so Qt changes only at rebuild.
- `opacity.{applications,desktop,popups,terminal}` (floats from 0.0 to
  1.0, default 1.0, as in Stylix) is static. Plywood always sets
  `stylix.opacity` from it at normal priority, so users remove their own,
  and NixOS-level Stylix opacity (`followSystem`) yields. Below 1.0, the
  kitty target sets `background_opacity` and the btop target
  `theme_background = false` as defaults, so they work without Stylix and
  agree with its values. Other consumers (bars, notifications) read it
  through Stylix or `programs.plywood.opacity`.
- `config.lib.plywood.fonts` holds the pinned `{ name, package }` of each
  declared role, `emoji` when set, and `sizes`, for apps configured in Nix.
- Fontconfig (`targets.fontconfig.enable`, default true, both modules):
  `fonts.fontconfig.defaultFonts` gets the pinned fonts and the emoji font.
  The NixOS side also adds them to `fonts.packages`. In Home Manager, a
  `fontconfig` target renders aliases for the declared roles (its
  template is built in Nix, since font variables exist only for declared
  roles), linked as `~/.config/fontconfig/conf.d/10-plywood-fonts.conf`.
  Fontconfig reads user files (`50-user.conf`) before the `52-*` defaults,
  and the first preferred family wins, so apps that start after a `font
  set` preview get the font on screen. It turns off Stylix's fontconfig
  target only when all three roles and `emoji` are declared, so Stylix's
  defaults (such as Noto Color Emoji) fill any family left out.
- Writes the manifest with explicit `renderedDir` and `previewPath`, so
  activation does not depend on XDG variables.
- Activation runs after `linkGeneration` with the store manifest path. It is
  non-fatal: a failure prints a warning. As a NixOS module, Home Manager
  activates at boot. Standalone Home Manager does not, so only there a
  `plywood-login` user service runs the same command at login
  (`submoduleSupport.enable` tells the two apart). Unchanged outputs are
  not rewritten or reloaded, so repeat runs are cheap. The exception is
  outputs that record a dconf value (`gtk-scheme`, `gtk-accent`,
  `gtk-font`, `gtk-icons`): activation removes them first and runs after
  Home Manager's `dconfSettings`, because Home Manager resets dconf keys
  an earlier generation set (removing Stylix reset `color-scheme`, so
  websites fell back to light).
- kitty: `include <renderedDir>/kitty.conf` appended with `mkAfter`, then
  `kitty-font.conf` when `fonts.monospace` is set, so it overrides Stylix's
  `font_family`. `font_size` is `fonts.sizes.terminal`, a static default.
  kitty logs and ignores a missing include.
- GTK: the `gtk-font` target runs `dconf write` on `font-name`, the key
  Home Manager's `gtk.font` (and so Stylix) sets at activation. Without a
  session bus (boot activation) the write fails silently; Stylix's GTK
  target then still sets the pinned font.
- Flatpak (`targets.gtk.flatpak.enable`, needs `colors.enable`): sandboxed
  apps cannot read the host's `gtk.css` or follow links into the store.
  Activation copies the GTK base theme (`gtk.theme`, else `adw-gtk3`) to
  `~/.themes/plywood` as real files, with `@import url("file://<renderedDir>/gtk.css")`
  appended to each `gtk-{3,4}.0/gtk{,-dark}.css`. Global overrides set
  `GTK_THEME=plywood` and read-only access to that folder and
  `renderedDir`, through nix-flatpak's `services.flatpak.overrides` when
  imported, else `~/.local/share/flatpak/overrides/global`. It turns off
  Stylix's `flatpakSupport`, which writes the same overrides. Apps pick up
  a preview when they start (verified with Bottles, GTK 3 and libadwaita).
- btop: `~/.config/btop/themes/plywood.theme` links out of the store to the
  rendered file, and `color_theme = "plywood"`. btop only reads themes from
  its themes folders.
- Zed: `~/.config/zed/themes/plywood.json` links to the rendered theme, and
  `userSettings.theme = "Plywood"`. Zed watches its themes folder
  (`watch_themes` in `crates/zed/src/main.rs`), which does not see changes
  behind the link, so the reload is `touch -h` on the link. Zed only
  watches the folder if it exists at startup, so after the switch that
  creates it, Zed needs one restart (seen on a real system). Fonts are
  static defaults in `userSettings`: the pinned monospace and sansSerif
  families, and the terminal and applications sizes in pixels (4/3 of the
  points, as in Stylix).
- Chromium: a theme extension in `<renderedDir>/chromium`, loaded with
  `--load-extension` through `commandLineArgs` (Chromium, Brave, Vivaldi)
  or Helium's `flags`. Browsers read it at startup. A `BrowserThemeColor`
  policy overrides it, so the NixOS module turns off Stylix's Chromium
  target.
- niri: no wiring. The user adds `include optional=true
  "<renderedDir>/niri.kdl"` at the end of the niri config. niri watches
  included files, and merges `cursor` sections across includes. Active rings and borders use `accent`, inactive ones
  `selection` (niri-flake's Stylix target uses base03 there).
- Screws: `<renderedDir>/screws.json`; Screws' own module points at it
  once Screws reads Plywood's schema (see the Screws contract below).
- Stylix: sets `base16Scheme` (from the state file via `nix/lib.nix`, or the
  declared scheme's YAML path) and `polarity`, and sets
  `stylix.targets.<target>.colors.enable = false` for targets Plywood
  themes, so Stylix keeps their fonts and opacity. This needs a Stylix
  version whose targets use `mkTarget`. Stylix options are only set under
  `optionalAttrs (options ? stylix)`, so the module works without Stylix.
- Stylix fonts: for each declared role, `stylix.fonts.<role>` gets the
  pinned font with its package, looked up among the declared fonts and
  candidates. `stylix.fonts.emoji` gets `fonts.emoji` when set, and
  `stylix.fonts.sizes` gets `fonts.sizes`. A pinned font missing from both
  falls back to the declared font with an evaluation warning, as in
  plywood-core. These are normal-priority definitions, so users declare
  fonts and sizes in `programs.plywood.fonts`, not in `stylix.fonts`.
  NixOS-level Stylix fonts (`followSystem`) are defaults and yield.
  `lib.stylixFromState` does not carry fonts, since a state has no packages.
- When Stylix gets the declared scheme (no `stateFile`), a scheme missing
  from `schemeDirs` fails evaluation. Finding it reads `base16-schemes` at
  eval time, as Stylix's own `base16Scheme` path does.
- `config.lib.plywood.palette` is the same source as `#rrggbb` palette keys
  (`base00`..). `config.lib.plywood.polarity` is the pinned polarity, or
  the declared one when there is no pin. The console target uses this
  palette, so it does not need a pin.
- Semantic colors: `config.lib.plywood.semantic` holds `#rrggbb` for each
  role, `accent`, and `hues.<hue>`, from the pinned state (or, without
  `stateFile`, the declared scheme YAML in `schemeDirs`), with
  `appearance.accent` and the `semantic.<role>` / `semantic.hues.<hue>`
  remaps. It is for apps configured in Nix, which change only at rebuild.
  Reading it with neither `stateFile` nor a declared scheme fails evaluation.
- NixOS-level Stylix: use the NixOS module below, or
  `plywood.lib.stylixFromState ./plywood/theme-state.json` (colors only).

## NixOS module

`programs.plywood` (`nix/nixos-module.nix`, flake output
`nixosModules.default`), with the options in `nix/common.nix`:

- `appearance` (with `accent`), `stateFile`, `schemeDirs`, `cursor`,
  `icons`, `opacity`, `fonts` (roles, emoji, sizes, and candidates), and `semantic`, as
  in Home Manager, plus `stylix.enable`,
  `targets.{fontconfig,cursor}.enable` (default: true), and `homeManager.shareSettings`
  (default true).
- Exposes `config.lib.plywood.semantic` and `config.lib.plywood.fonts`, as
  in Home Manager, for system apps configured in Nix (boot loader,
  greeter).
- Sets NixOS-level `stylix.base16Scheme`, `stylix.polarity`, `stylix.fonts`
  (roles, emoji, sizes), `stylix.cursor`, `stylix.icons`, and
  `stylix.opacity` from the pinned
  state and options, as the Home Manager module does. System targets
  (console, greeter, boot loader) change only at rebuild; they cannot
  preview. Users remove their own definitions of these Stylix options.
- With Home Manager as a NixOS module, adds a shared module that sets the
  same eight options as `mkDefault` in each user's `programs.plywood`, if
  the user imports the Home Manager module. A user's own value replaces
  the shared one; lists such as `fonts.candidates` do not merge. Its check of `options` sits
  under `config`, or the module's shape would recurse.

## Templates and targets

- Templates use tinted-theming builder variable names: `base0A-hex`,
  `base0A-hex-r`, `base0A-rgb-r`, `base0A-dec-r`, `scheme-name`,
  `scheme-slug`, `scheme-system`, `scheme-variant`,
  `scheme-is-light-variant`. Only `{{var}}`, `{{{var}}}`, and comments work.
  Sections fail with an error, as do unknown variables.
- Plywood adds font variables: `font-monospace`, `font-sans-serif`,
  `font-serif` (only for set roles), and `font-size-applications`,
  `font-size-terminal`, `font-size-desktop`, and `font-size-popups`, and
  `icon-theme` (only with `icons`).
- Plywood adds semantic colors, with the same `-hex`, `-hex-r`, `-rgb-r`,
  and `-dec-r` variants as palette keys: roles in kebab case
  (`background`, `background-alt`, `selection`, `border`, `foreground`,
  `foreground-alt`, `foreground-muted`, `foreground-on-accent`, `error`,
  `urgent`, `warning`, `success`, `info`), `accent`, and hues
  (`hue-red`..`hue-brown`). Defaults match `base00`..`base0F` as in the
  manifest section, so new templates should use them: remaps and the
  accent then reach every target.
- Built-in templates use hues for every `base08`..`base0F`, and roles only
  where the app field means that role and its default key matches the
  original template, so output with the `blue` accent and no remaps is
  unchanged. Exceptions: niri's inactive color is `selection` (base02,
  was base03), and Zed's borders stay `base02` (tinted-zed's choice), not
  `border`.
- Built-in default reload arguments are templates too, with the same
  variables. A `reload` from the manifest runs as written.
- `state-json` holds the theme on screen in the state schema. `theme-json`
  adds the resolved `semantic` colors (bare hex, `hues` nested).
- Built-in templates use Base24 bright ANSI slots (`base12`..`base17`) for
  kitty colors 9–14 and Zed's bright terminal colors. A Base16 scheme falls
  back to `base08`..`base0E`, so that output is unchanged.
- Built-in targets: `kitty` (`kitty.conf`, no reload: kitty watches its
  config), `kitty-font` (`kitty-font.conf`, `font_family`), `btop`
  (`btop.theme`, reload `pkill -USR2 -x btop`), `gtk` (`gtk.css`,
  `@define-color`; no reload: GTK reads it at startup), `gtk-scheme`
  (`prefer-dark`/`prefer-light`; reload `dconf write` of `color-scheme`,
  which xdg-desktop-portal-gtk serves), `gtk-accent` (GNOME named accent;
  reload `dconf write` of `accent-color`), `gtk-font`
  (`gtk-font.txt` records the value; reload `dconf write
  /org/gnome/desktop/interface/font-name`), `gtk-icons` (`gtk-icons.txt`
  records the value; reload `dconf write` of `icon-theme`), `qt` (`qt6ct-colors.conf`, a
  21-color qt6ct palette; no reload: apps read it at startup), `niri`
  (`niri.kdl`, focus-ring and border colors, no reload), `zed` (`zed.json`,
  a theme named "Plywood" from tinted-zed's base16 template, MIT; no default
  reload), `screws` (`screws.json`, `theme-json`; reload `screws ctl theme
  reload`), and `palette-json` (`palette.json`).
- Enabling the Qt target turns off Stylix's Qt target, which uses Kvantum,
  and copies Stylix's fonts into `qt6ct.conf`, and its icon theme unless
  Plywood's `icons` is set.
- Initial scope stays at the 6–8 live targets from the concept: Screws,
  Niri, GTK 3/4 + XDG portal, one terminal, one editor, Qt (`qt6ct`), and
  `btop`. Do not add static targets (SDDM, Plymouth, Firefox, GRUB).

## Reloading apps

No single reload mechanism fits every app. Pick the best fit per app, and
check what established shells (Omarchy, Noctalia, Caelestia, Ryoku) already
do for that app first. Keep it simple. In order of preference:

1. Nothing, when the app watches its config or follows the desktop color
   scheme (Alacritty `live_config_reload`, Hyprland, kitty/Ghostty
   light/dark auto themes).
2. The app's own reload command or IPC (`screws ctl theme reload`,
   `hyprctl reload`, `makoctl reload`, `gsettings`).
3. A signal, only when the app handles it, matched by exact process name
   (`pkill -x`). The default action of `SIGUSR1`/`SIGUSR2` is to terminate,
   so a wrong match or an old version without a handler loses user work.
4. A restart, only for stateless daemons. Never restart terminals or
   editors.

Known fits (verify the version and process name when adding the target).
On NixOS, wrapped programs run as `.<name>-wrapped`, so `pkill -x <name>`
misses them; check with `ps -o comm=` on a real system:

| App          | Reload                                                            | Precedent                |
| ------------ | ----------------------------------------------------------------- | ------------------------ |
| Screws       | `screws ctl theme reload`                                         | Screws' own ctl          |
| kitty        | none (`auto_reload_config`, kitty >= 0.47.1)                      | kitty docs               |
| Ghostty      | `pkill -USR2 -x ghostty`                                          | Omarchy, Noctalia        |
| Alacritty    | none (`live_config_reload`)                                       | Omarchy (`touch` config) |
| Helix        | `pkill -USR1 -x hx` (Helix >= 22.12)                              | Helix docs               |
| btop         | `pkill -USR2 -x btop` (btop >= 1.3.1)                             | Omarchy, Caelestia       |
| GTK          | `dconf write` `color-scheme` and `accent-color`; CSS at app start | Noctalia, Caelestia      |
| Qt (`qt6ct`) | none; apps pick the palette up on restart                         | Caelestia, Noctalia      |
| niri         | none (included files are watched, niri >= 25.11)                  | niri docs                |
| Zed          | `touch -h` the themes entry (themes folder is watched)            | Zed source               |
| Foot, Neovim | not decided; research before adding                               |                          |

Do not edit users' config files in place (Noctalia's `sed` approach). The
Home Manager module wires includes once.

## Dev commands

The toolchain comes from the flake devShell. With direnv loaded, run `cargo`
directly. Otherwise prefix with `direnv exec .` or use `nix develop -c`.

```sh
direnv exec . cargo build
direnv exec . cargo run -- --manifest path/to/manifest.json status
direnv exec . cargo test --workspace
nix build            # builds .#plywood and runs its tests
nix flake check
nix fmt              # nixfmt-tree: formats every *.nix file
```

Flakes ignore untracked files. `git add` new files before running `nix`
commands.

## Required checks before finishing

```sh
direnv exec . cargo fmt --all --check
direnv exec . cargo clippy --workspace --all-targets -- -D warnings
direnv exec . cargo test --workspace
nix flake check
```

Run `nix build` too when `Cargo.lock`, `flake.nix`, or `nix/` change.

## Conventions

- No `unsafe`. The workspace sets `unsafe_code = "forbid"`.
- Write state and rendered files with `plywood_core::write_atomic` (temp
  file in the same directory, then `rename`).
- Keep blocking work off reload paths. Reloads are spawned, never awaited.
  One failing target must not block the others.
- `apply` must return quickly. Screws waits for its hook to exit.
- `apply` holds `.plywood.lock` in the rendered dir, so concurrent applies
  run one at a time. Keep the lock out of the config repo.
- Keep domain logic in `plywood-core`. Keep `crates/plywood` a thin CLI.
- Add workspace dependencies in the root `[workspace.dependencies]` and
  reference them with `.workspace = true`.

## Constraint: current Screws contract

Sibling project `../screws` reads its own `theme-state.json` and can run
`onThemeChange = [ "plywood" "apply" ]` after it writes that file. Its
schema is `ThemeState` in `../screws/crates/screws-core/src/theme.rs`. It
differs from Plywood's:

- Screws writes its own file at `$XDG_CONFIG_HOME/screws/theme-state.json`.
  Its config `themeStatePath` overrides that path, then `SCREWS_THEME_STATE`.
- Polarity is `ink`/`paper`. Palette key is `base16` with lowercase
  `base0a`. Its `accent` field is a preset enum (`amber`, `lime`, `cyan`,
  `magenta`, `violet`). Its `fonts` field uses snake_case keys.
- The hook passes no scheme. It gets `SCREWS_THEME_STATE`,
  `SCREWS_POLARITY`, `SCREWS_ACCENT`, and `SCREWS_SCHEME`, with stdio set to
  null, and Screws waits for it to exit.

The `screws` target writes Plywood's schema, not this one, so Screws gets
nothing useful from it until Screws reads Plywood's schema (migration in
progress in the Screws repo, branch `plywood-migration`).

Bare `plywood apply` re-applies the state on screen. It does not read
Screws' file, so the hook does not sync Screws' changes into Plywood. Until
Screws migrates, the hook must still not fail or stall. Moving Screws to
Plywood-owned state needs changes in Screws.
