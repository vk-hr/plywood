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

Prototype. `apply`, `polarity`, `font`, `accent`, `pin`, `reset`,
`status`, `scheme list`, and `target list` work. Targets: kitty, btop, Zed, niri,
Screws, the GTK UI font, and `palette-json`. The Home Manager module wires
them and feeds Stylix; the NixOS module feeds system-level Stylix (console,
greeter). The daemon and IPC are not built yet. See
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
`monospace`, GTK's `font-name` (through dconf) for `sansSerif`, and the
fontconfig `monospace`, `sans-serif`, and `serif` aliases, which apps read
when they start. `fonts.emoji` and `fonts.sizes` are static. A pinned font
sets `stylix.fonts.<role>`, so Stylix applies it everywhere else on the next
rebuild. Declare sizes and the emoji font here too, not in `stylix.fonts`.

Icons follow the polarity. Declare them here instead of in `stylix.icons`.
GTK apps switch icon themes live with a polarity preview; Qt apps get the
pinned polarity's theme at rebuild:

```nix
programs.plywood.icons = {
  package = pkgs.papirus-icon-theme;
  dark = "Papirus-Dark";
  light = "Papirus";
};
```

The cursor is static. Declare it here instead of in `stylix.cursor`.
Plywood passes it to GTK, X11, the `XCURSOR_*` variables, Stylix, and the
rendered `niri.kdl`:

```nix
programs.plywood.cursor = {
  name = "Bibata-Modern-Classic";
  package = pkgs.bibata-cursors;
  size = 24;
};
```

Opacity is static too. Declare it here instead of in `stylix.opacity`.
Plywood passes it to Stylix, and the terminal value to kitty and btop:

```nix
programs.plywood.opacity = {
  terminal = 0.9;
  popups = 0.8;
};
```

Kitty, btop, and Zed are themed when their `programs.<app>` is enabled,
and Screws when `programs.screws` is. With Stylix imported, Plywood sets
`stylix.base16Scheme` and `stylix.polarity` from the pinned theme and turns
off Stylix colors for the apps it themes. Stylix keeps their fonts.

Zed picks up the theme folder only if it existed when Zed started, so
restart Zed once after the first switch that enables it.

niri has no Home Manager wiring to hook into, so enable
`programs.plywood.targets.niri` and add this line at the end of your niri
config (niri 26.04 or later):

```kdl
include optional=true "~/.cache/plywood/rendered/niri.kdl"
```

### Semantic colors

Templates and Nix configs can name what a color is for instead of a
palette slot: `background`, `backgroundAlt`, `selection`, `border`,
`foreground`, `foregroundAlt`, `foregroundMuted`, `foregroundOnAccent`,
`error`, `urgent`, `warning`, `success`, `info`, `accent`, and the hues
`red`..`brown` (`base08`..`base0F`). The accent is a hue you can preview
and pin like a scheme. Remaps apply to every scheme:

```nix
programs.plywood = {
  appearance.accent = "purple";   # until a pin sets another
  semantic.border = "base02";     # roles take a palette key
  semantic.hues.red = "base12";   # so do hues (Base24 keys fall back on Base16)
};
```

Built-in targets use these where the app field fits, so the accent and
hue remaps reach all of them (Zed keeps its own border color). Templates
use `{{accent-hex}}`, `{{background-alt-hex}}`, `{{hue-red-hex}}`, and so
on. Apps configured in Nix read the pinned colors
from `config.lib.plywood.semantic` (`#rrggbb`; hues under `.hues`); they
change at rebuild, not with previews.

### System-level Stylix (console, greeter)

Import `plywood.nixosModules.default` in NixOS and declare the shared
settings there instead. It sets NixOS-level `stylix.base16Scheme`,
`stylix.polarity`, and `stylix.fonts` from the pinned state, so the console,
the greeter, and other system targets follow a pin after the next rebuild.
Remove your own definitions of those Stylix options; they would conflict.
Home Manager users get the shared settings as defaults and only set
`enable` and `statePath`:

```nix
# NixOS
programs.plywood = {
  enable = true;
  appearance = { dark = "gruvbox-dark-hard"; light = "gruvbox-light-hard"; };
  # stateFile = ./plywood/theme-state.json;
  fonts.monospace = { name = "JetBrainsMono Nerd Font"; package = pkgs.nerd-fonts.jetbrains-mono; };
};

# Home Manager (still imports plywood.homeManagerModules.default)
programs.plywood = {
  enable = true;
  statePath = "/home/me/nixos-config/plywood/theme-state.json";
};
```

## CLI

```sh
plywood apply [SCHEME]           # preview; slug or .yaml path; none = re-apply
plywood polarity toggle          # preview the declared dark <-> light scheme
plywood polarity set <dark|light>
plywood font list                # fonts a preview may pick
plywood font set <monospace|sansSerif|serif> <NAME>
plywood accent set <HUE>         # red orange yellow green cyan blue purple brown
plywood wallpaper set <PATH>     # store a path; does not extract a palette
plywood wallpaper clear
plywood pin                      # record the theme on screen in your config repo
plywood reset                    # drop the preview, back to the pinned theme
plywood status [--json]
plywood scheme list
plywood target list
plywood daemon                   # own theme changes; the CLI uses it when it is up
plywood ipc send <JSON>          # one request; needs a running daemon
plywood ipc subscribe            # print change events until the daemon stops
```

All commands read `$XDG_CONFIG_HOME/plywood/manifest.json`, or the path
given with `--manifest` or `$PLYWOOD_MANIFEST`. See
[`AGENTS.md`](AGENTS.md) for the manifest and state formats.

## Targets

Wired by the Home Manager module when enabled: Screws, niri (you add the
`include`), GTK colors and the portal color-scheme, the GTK UI font, kitty,
Zed, Qt (`qt6ct`), and btop. `targets.custom.<name>` adds a live target from
your own template. GTK CSS and the Qt palette apply when an app starts;
polarity and the named GTK accent update live. `targets.gtk.flatpak.enable`
themes Flatpak apps too, through a copied theme and global overrides.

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

Requires Nix with flakes. The devShell provides the Rust tools, `pre-commit`,
`nixfmt`, and `oxfmt`.

```sh
direnv allow               # or: nix develop
pre-commit install         # enable the Git pre-commit hook
cargo build
cargo test --workspace
nix build                  # package, with tests
nix flake check
nix run . -- --help
```

The hook formats staged Nix, Rust, Markdown, JSON, YAML, and TOML files, lints
Rust with Clippy, and checks whitespace, line endings, and file syntax. If a
formatter changes a file, review and stage the changes, then retry the commit.
Run `pre-commit run --all-files` to check the whole repository manually.

## License

MIT. See [LICENSE](LICENSE).
