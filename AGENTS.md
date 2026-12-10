# AGENTS.md

## Purpose

Plywood adds runtime theme switching to a Stylix-based NixOS and Home
Manager setup. Users declare their first appearance in Nix. Plywood owns the
theme state after that: the CLI and other apps change it without a rebuild,
and Plywood records each change in the user's config repo so the next
rebuild feeds it to Stylix. Plywood renders per-app templates into
`~/.cache/plywood/rendered/` and runs live-reload actions. Home Manager wires
the mutable include hooks once.

Stylix is the base for now. Static targets stay on Stylix. Long term, Plywood
may change how target colors are applied, but do not reimplement Stylix
targets unless asked.

Schemes come from the `tinted-theming/schemes` gallery, as in Stylix. The
nixpkgs `base16-schemes` package ships only the Base16 set
(`share/themes/*.yaml`). Base24 schemes need the upstream repo.

`docs/concept.md` is the product source of truth. Read it before any design
work. Do not edit it unless asked.

Status: prototype. `apply`, `polarity`, `status`, `scheme list`, and
`target list` work with three test targets. `daemon` and `ipc` are stubs.
The Home Manager module is not built yet.

## Repo layout

```
Cargo.toml              workspace root (shared deps, lints, metadata)
crates/plywood-core/    library: domain model and engine
  src/scheme.rs         tinted-theming YAML, Base16/Base24 palette, polarity
  src/manifest.rs       manifest.json from the Home Manager module
  src/state.rs          theme-state.json (owned by Plywood)
  src/engine.rs         apply pipeline: scheme -> render -> state -> reload
  src/render.rs         Mustache variable subset, tinted-theming variables
  src/target.rs         built-in targets and target resolution
  src/reload.rs         non-blocking reload commands
  src/daemon.rs         stub: long-running state owner
  src/ipc.rs            stub: client protocol
  templates/            built-in target templates
crates/plywood/         binary `plywood`: every layer is a subcommand
flake.nix               packages, apps, overlay, devShell, checks, formatter
nix/package.nix         rustPlatform.buildRustPackage derivation
docs/concept.md         product concept
```

Planned, not built yet: a Home Manager module (`nix/home-module.nix`, exported
as `homeManagerModules.default`).

## CLI

One binary exposes every layer:

```
plywood [--manifest PATH] apply [SCHEME]      # slug or .yaml path; none = re-apply
plywood polarity toggle | set <dark|light>
plywood status [--json]
plywood scheme list
plywood target list
plywood daemon                                # stub
plywood ipc send <JSON> | subscribe           # stub
```

The manifest defaults to `$XDG_CONFIG_HOME/plywood/manifest.json`, or
`$PLYWOOD_MANIFEST`. For now the CLI runs the engine directly. Once the
daemon exists, the CLI should go through IPC when a daemon is running.

## Manifest (contract with the Home Manager module)

```json
{
  "version": 1,
  "statePath": "/home/me/nixos-config/plywood/theme-state.json",
  "renderedDir": "/home/me/.cache/plywood/rendered",
  "schemeDirs": ["/nix/store/...-base16-schemes/share/themes"],
  "appearance": { "polarity": "dark", "dark": "gruvbox-dark-hard", "light": "gruvbox-light-hard" },
  "targets": [
    { "name": "kitty" },
    { "name": "btop", "output": "btop.theme" },
    { "name": "custom", "template": "/path/to/custom.mustache", "reload": ["pkill", "-USR1", "foo"] }
  ]
}
```

- Relative paths resolve against the manifest's directory.
- `appearance` is the user's declared first appearance. It must name a scheme
  for its `polarity`. `polarity toggle`/`set` switch to the declared scheme
  for the other polarity. `polarity set` to the current polarity keeps a
  scheme chosen at runtime.
- `renderedDir` defaults to `$XDG_CACHE_HOME/plywood/rendered`.
- A target `name` selects a built-in unless `template` is set. `output` is
  relative to `renderedDir` and must not contain `..`. Omit `reload` for the
  built-in default; `[]` disables it.
- Config errors fail at load: unknown target names, unsafe or empty outputs,
  and duplicate names or outputs. Runtime render or reload failures affect
  only their own target.
- A newer `version` is reported before any unknown-field error.

## Theme state

- Plywood is the only writer of `theme-state.json`. Other apps (Screws,
  keybinds, scripts) change the theme through the `plywood` CLI or, later,
  IPC. They never write the file.
- The file lives in the user's config repo (`statePath`), so pure flake
  rebuilds can read it. The planned Home Manager module reads it with
  `builtins.fromJSON` and sets `stylix.base16Scheme` and `stylix.polarity`.
  The user must `git add` the file once, because flakes ignore untracked
  files.
- If the file does not exist, `plywood apply` seeds it from `appearance`.
- If the file is unreadable, bare `plywood apply` fails. Explicit requests
  (`apply <scheme>`, `polarity ...`) warn and replace it.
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
  "wallpaper": null
}
```

- `polarity` is `dark` or `light`. Palette keys follow the tinted-theming
  spec (`base0A`, uppercase hex digit). Values are bare lowercase hex. Base24
  adds `base10`..`base17`.
- Open: IPC transport, change notifications, and accent/font fields.

## Templates and targets

- Templates use tinted-theming builder variable names: `base0A-hex`,
  `base0A-hex-r`, `base0A-rgb-r`, `base0A-dec-r`, `scheme-name`,
  `scheme-slug`, `scheme-system`, `scheme-variant`,
  `scheme-is-light-variant`. Only `{{var}}`, `{{{var}}}`, and comments work.
  Sections fail with an error, as do unknown variables.
- Built-in test targets: `kitty` (`kitty.conf`, reload
  `pkill -USR1 -x kitty`), `btop` (`btop.theme`, reload
  `pkill -USR2 -x btop`), and `palette-json` (`palette.json`).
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

Known fits (verify the version and process name when adding the target):

| App | Reload | Precedent |
|---|---|---|
| Screws | `screws ctl theme reload` | Screws' own ctl |
| kitty | `pkill -USR1 -x kitty` | Omarchy, Ryoku |
| Ghostty | `pkill -USR2 -x ghostty` | Omarchy, Noctalia |
| Alacritty | none (`live_config_reload`) | Omarchy (`touch` config) |
| Helix | `pkill -USR1 -x hx` (Helix >= 22.12) | Helix docs |
| btop | `pkill -USR2 -x btop` (btop >= 1.3.1) | Omarchy, Caelestia |
| GTK | `gsettings ... color-scheme prefer-dark/light` | Caelestia, Noctalia |
| Qt (`qt6ct`) | none; apps pick it up on restart | Caelestia, Noctalia |
| Niri, Foot, Neovim, Zed | not decided; research before adding | |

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
nix fmt              # nixfmt for *.nix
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

Bare `plywood apply` re-applies Plywood's recorded state. It does not read
Screws' file, so the hook does not sync Screws' changes into Plywood. Until
Screws migrates, the hook must still not fail or stall. Moving Screws to
Plywood-owned state needs changes in Screws.
