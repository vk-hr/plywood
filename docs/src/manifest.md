# Manifest

The manifest tells `plywood` where everything is. The Home Manager module
writes it to `~/.config/plywood/manifest.json` (a store link), so you only
write one by hand to use Plywood without Home Manager, or to test.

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
      "output": "custom.conf",
      "reload": ["pkill", "-USR1", "-x", "foo"]
    }
  ]
}
```

## Fields

| Field         | Meaning                                                              |
| ------------- | -------------------------------------------------------------------- |
| `version`     | `1`. A newer version is reported before any unknown-field error.     |
| `statePath`   | The repo state file `pin` writes.                                    |
| `pinnedState` | The generation's copy of it. Without it, `appearance` is pinned.     |
| `previewPath` | Default `$XDG_STATE_HOME/plywood/preview.json`.                      |
| `autoPin`     | Default `false`. Write every change to `statePath`.                  |
| `renderedDir` | Default `$XDG_CACHE_HOME/plywood/rendered`.                          |
| `schemeDirs`  | Folders searched for `<slug>.yaml`, in order.                        |
| `appearance`  | Declared polarity, scheme per polarity, and accent (default `blue`). |
| `semantic`    | Role and hue remaps to palette keys. `accent` is a hue, not a role.  |
| `fonts`       | Declared font per role, candidates, and sizes.                       |
| `icons`       | Optional icon theme per polarity.                                    |
| `targets`     | Targets to render.                                                   |

Relative paths resolve against the manifest's folder. `appearance` must
name a scheme for its `polarity`.

## Targets

- `name` alone selects a built-in target. See `plywood target list`.
- `template` makes it a custom target.
- `output` is relative to `renderedDir`, without `..`. Built-ins have a
  default.
- `reload` is an argv list. Omit it for the built-in default; `[]` turns
  it off.

Config errors fail at load: unknown target names, unsafe or empty
outputs, and duplicate names or outputs. Render and reload failures at
runtime affect only their own target.
