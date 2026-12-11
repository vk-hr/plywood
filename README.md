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
from the same `tinted-theming` gallery Stylix uses. Each generation pins a
theme. At runtime you preview other themes from the CLI or from apps such
as [Screws](https://github.com/vk-hr/screws), and running apps reload, with
no rebuild. When you like one, `plywood pin` records it in your config
repo, and the next rebuild pins it and feeds it to Stylix. Stylix stays the
base for static targets.

## Status

Prototype. `apply`, `polarity`, `font`, `pin`, `reset`, `status`,
`scheme list`, and `target list` work with a few test targets: `kitty`,
`kitty-font`, `btop`, `gtk-font`, and `palette-json`. The Home Manager
module themes kitty, btop, and the GTK UI font, and feeds Stylix. The daemon and IPC are not built yet. See
[`docs/concept.md`](docs/concept.md) for the design.

## Architecture

1. **Home Manager module.** Wires one mutable include per
   enabled target into `~/.cache/plywood/rendered/`. Emits
   `~/.config/plywood/manifest.json` with the state paths, scheme
   directories, declared appearance, and targets. Pins the state file from
   your config repo in the generation and passes it to Stylix. Applies the
   pinned state at switch and boot.
2. **Rust daemon / CLI (`plywood`).** Owns the preview and the repo state
   file. Loads the scheme, renders enabled targets atomically, and starts
   reload actions without waiting on them.
3. **Clients.** The CLI, keybinds, and desktop shells such as Screws change
   the theme through `plywood`. Shells carry no app-specific templates.

## Setup

Add Plywood to your flake inputs and import
`plywood.homeManagerModules.default`:

```nix
programs.plywood = {
  enable = true;
  appearance = {
    polarity = "dark";
    dark = "gruvbox-dark-hard";
    light = "gruvbox-light-hard";
  };
  # A writable checkout of this config. The folder must exist; commit a
  # `.gitkeep` in it so fresh clones have it.
  statePath = "/home/me/nixos-config/plywood/theme-state.json";
  # Uncomment after the first `plywood pin` and `git add`:
  # stateFile = ./plywood/theme-state.json;
};
```

To preview fonts, declare them here instead of in `stylix.fonts`, and list
the other fonts you want to try. Previews can only pick installed fonts, so
Plywood installs them all:

```nix
programs.plywood.fonts = {
  monospace = { name = "JetBrainsMono Nerd Font"; package = pkgs.nerd-fonts.jetbrains-mono; };
  sansSerif = { name = "Inter"; package = pkgs.inter; };
  candidates = [
    { name = "Iosevka"; package = pkgs.iosevka; }
    { name = "IBM Plex Sans"; package = pkgs.ibm-plex; }
  ];
};
```

Plywood themes only the roles you declare: kitty's `font_family` for
`monospace`, and GTK's `font-name` (through dconf) for `sansSerif`. Sizes
stay with Stylix. A pinned font sets `stylix.fonts.<role>`, so Stylix
applies it everywhere else on the next rebuild.

Kitty and btop are themed when `programs.kitty` or `programs.btop` is
enabled. With Stylix imported, Plywood sets `stylix.base16Scheme` and
`stylix.polarity` from the pinned theme and turns off Stylix colors for the
apps it themes. Stylix keeps their fonts. For NixOS-level Stylix (boot
loader, login screen), use the same file:

```nix
stylix = plywood.lib.stylixFromState ./plywood/theme-state.json // { enable = true; };
```

## CLI

```sh
plywood apply [SCHEME]           # preview; slug or .yaml path; none = re-apply
plywood polarity toggle          # preview the declared dark <-> light scheme
plywood polarity set <dark|light>
plywood font list                # fonts a preview may pick
plywood font set <monospace|sans-serif|serif> <NAME>
plywood pin                      # record the theme on screen in your config repo
plywood reset                    # drop the preview, back to the pinned theme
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

## Pinning and previews

Each generation pins a theme, so rolling back a generation rolls back the
theme, and every boot starts with the pinned theme. Runtime changes are
previews. They live in `~/.local/state/plywood/preview.json`, outside your
repo, until `plywood reset` or the next switch or boot drops them.

To keep a preview, run `plywood pin`, then rebuild. This needs:

- **A writable checkout.** `statePath` must point into a checkout your user
  can write, not a root-owned `/etc/nixos`. Its folder must already exist:
  `plywood pin` refuses to create it, so a missing or unmounted checkout
  fails loudly. Git does not track empty folders, so commit a `.gitkeep`
  in it until the first pin, or fresh clones will lack it.
- **A tracked state file.** `git add` it once, because flakes ignore
  untracked files. Each pin then shows up as a change in your repo, and
  other machines see it only after you commit it. Hosts that share one
  repo share one theme unless each sets its own `statePath`.

**Silent pin (`autoPin`, off by default).** Every theme change also writes
the repo state file, so the next rebuild pins it without `plywood pin`, and
a preview survives a reboot until then. The cost: any rebuild, even one for
a package update, pins whatever you previewed last.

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
