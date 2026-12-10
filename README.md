# Plywood

Live theme switching for Stylix-based NixOS and Home Manager setups.

## Problem

NixOS theming is split into two worlds:

- **Build-time (Stylix):** strong NixOS and Home Manager integration and a
  clean Base16/Base24 model. Every theme change needs a rebuild, and running
  apps do not reload.
- **Runtime (`matugen`, `wallust`, `pywal`, `tinted-theming`):** fast
  switching and wallpaper palettes. These tools fight Home Manager's
  read-only `/nix/store` symlinks, so users hand-wire
  `mkOutOfStoreSymlink`, includes, and reload scripts.

Plywood joins them. You declare your appearance in Nix and pick schemes
from the same `tinted-theming` gallery Stylix uses. Plywood then owns the
theme state. You change the theme at runtime from the CLI or from apps such
as [Screws](https://github.com/vk-hr/screws), and running apps reload. Each
change is recorded in your config repo, so the next rebuild feeds it to
Stylix. Stylix stays the base for static targets.

## Status

Prototype. `apply`, `polarity`, `status`, `scheme list`, and `target list`
work with three test targets: `kitty`, `btop`, and `palette-json`. The
daemon, IPC, and Home Manager module are not built yet. See
[`docs/concept.md`](docs/concept.md) for the design.

## Architecture

1. **Home Manager / NixOS module** (planned). Wires one mutable include per
   enabled target into `~/.cache/plywood/rendered/`. Emits
   `~/.config/plywood/manifest.json` with the state path, scheme
   directories, declared appearance, and targets. Reads the recorded state
   from your config repo and passes it to Stylix on rebuild.
2. **Rust daemon / CLI (`plywood`).** Owns the theme state. Loads the
   scheme, renders enabled targets atomically, records `theme-state.json`,
   and starts reload actions without waiting on them.
3. **Clients.** The CLI, keybinds, and desktop shells such as Screws change
   the theme through `plywood`. Shells carry no app-specific templates.

## CLI

```sh
plywood apply [SCHEME]           # slug or .yaml path; none = re-apply current
plywood polarity toggle          # declared dark <-> light scheme
plywood polarity set <dark|light>
plywood status [--json]
plywood scheme list
plywood target list
plywood daemon                   # not implemented yet
plywood ipc send|subscribe       # not implemented yet
```

All commands read `$XDG_CONFIG_HOME/plywood/manifest.json`, or the path
given with `--manifest` or `$PLYWOOD_MANIFEST`. See
[`AGENTS.md`](AGENTS.md) for the manifest and state formats.

## Planned initial targets

- Screws
- Niri (included `.kdl`)
- GTK 3/4 and XDG portal (CSS `@import`, `gsettings color-scheme`)
- Terminal: Kitty, Foot, or Ghostty
- Editor: Helix, Neovim, or Zed
- Qt (`qt6ct`)
- `btop`

Static targets (SDDM, Plymouth, Firefox, GRUB) stay on Stylix.

## Development

Requires Nix with flakes. The devShell provides `rustc`, `cargo`, `clippy`,
`rustfmt`, and `rust-analyzer`.

```sh
direnv allow               # or: nix develop
cargo build
cargo test --workspace
nix build                  # package, with tests
nix flake check
nix run . -- --help
```

## License

MIT. See [LICENSE](LICENSE).
