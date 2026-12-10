# Plywood — Live-Reloadable Declarative Theming for NixOS

> Concept note for a standalone NixOS/Home Manager theming project that bridges the gap between build-time declarative theming (Stylix) and instant runtime theme switching.

## Problem

NixOS theming today is split into two incompatible worlds:

- **Declarative / build-time (Stylix):** strong NixOS and Home Manager integration, clean Base16/Base24 model, broad app coverage — but every theme change requires a Nix evaluation and rebuild (or pre-built specialisations), and running apps are not live-reloaded.
- **Imperative / runtime (`matugen`, `wallust`, `pywal`, `tinted-theming`):** fast runtime switching and wallpaper palette extraction — but they fight Home Manager's read-only `/nix/store` symlinks, forcing users to manually hack `mkOutOfStoreSymlink`, config includes, and reload scripts.

**Plywood** unifies both: **Home Manager declares which apps are themed and wires mutable include hooks once; a fast Rust daemon/CLI owns the active palette, template rendering, and live app reloads.**

## Core Architecture

### 1. Color Contract: Base16 / Base24 (`tinted-theming`)
- Adopt the open **Base16 / Base24** scheme format (`base00`–`base0F`, plus `base10`–`base17` when Base24 is used) alongside `polarity` (`dark`/`light`), semantic accent/signal overrides, optional wallpaper path, and font metadata.
- Inherit hundreds of existing `tinted-theming/schemes` palettes and community templates out of the box, while staying 100% compatible with Stylix's color namespace.

### 2. Three Clean Layers
1. **Home Manager / NixOS Module (`plywood`):**
   - For each enabled target app, wires a single mutable `include` / `@import` or `mkOutOfStoreSymlink` pointing into `~/.cache/plywood/rendered/<target>`.
   - Emits a declarative manifest (`~/.config/plywood/manifest.json`) describing enabled targets, output paths, template sources, and reload commands.
   - Optionally exposes a Nix helper that reads Plywood's active palette JSON (`builtins.fromJSON`) so **static / boot-time Stylix targets** (SDDM, Plymouth, Firefox, GRUB) can still converge on `nixos-rebuild switch` without Plywood having to reimplement every static target on day one.
2. **Rust Engine / CLI (`plywood`):**
   - Reads the manifest and active scheme (from a named Base16/Base24 preset, a custom YAML/JSON file, or an optional wallpaper extractor).
   - Atomically renders only the enabled targets into `~/.cache/plywood/rendered/` using Mustache/Tera templates (<5 ms).
   - Executes per-target live-reload actions non-blockingly (`SIGUSR1` for Kitty, `gsettings` for GTK `color-scheme`, Niri KDL auto-reload, D-Bus/IPC hooks for shells like Screws).
   - Persists active state atomically to `theme-state.json` so restarts and future rebuilds match.
3. **Clients (CLI, Screws, Keybinds):**
   - `plywood apply <scheme>` / `plywood polarity toggle` / `plywood status`
   - Desktop shells like **Screws** simply read Plywood's active JSON/IPC and send switch commands — zero app-specific templates inside the shell itself.

## Initial Target Scope (Keep Maintenance Sustainable)

Start with the 6–8 live-reloadable daily-driver targets instead of trying to match all of Stylix on day one:
- **Screws** (Base16 + polarity + accent JSON + live reload)
- **Niri** (focus ring / border / overview colors via included `.kdl`)
- **GTK 3 & GTK 4 + XDG Portal** (CSS `@import` + `gsettings color-scheme`)
- **Terminal** (Kitty / Foot / Ghostty with live signal reload)
- **Editor** (Helix / Neovim / Zed theme file + reload)
- **Qt** (`qt6ct` color scheme)
- **System monitor** (`btop` theme)

Static targets (SDDM, Plymouth, Firefox, etc.) can stay on Stylix and read Plywood's exported Base16 state on rebuild.
