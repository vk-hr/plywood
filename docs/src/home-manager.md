# Home Manager

Import `plywood.homeManagerModules.default`. All options live under
`programs.plywood`.

## Core options

| Option                 | Default                     | Meaning                                                                            |
| ---------------------- | --------------------------- | ---------------------------------------------------------------------------------- |
| `enable`               | `false`                     | Turn Plywood on.                                                                   |
| `package`              | the flake's `plywood`       | The `plywood` package.                                                             |
| `appearance.polarity`  | `"dark"`                    | Polarity the generation pins without `stateFile`.                                  |
| `appearance.dark`      | `null`                      | Scheme slug for dark polarity.                                                     |
| `appearance.light`     | `null`                      | Scheme slug for light polarity.                                                    |
| `appearance.accent`    | `"blue"`                    | Accent hue: `red`, `orange`, `yellow`, `green`, `cyan`, `blue`, `purple`, `brown`. |
| `appearance.wallpaper` | `null`                      | Wallpaper path. Plywood stores it; it does not extract colors.                     |
| `statePath`            | none                        | Absolute path of the repo state file. Its folder must exist.                       |
| `stateFile`            | `null`                      | The same file as a flake path. Set it after the first pin.                         |
| `autoPin`              | `false`                     | Write every change to `statePath`.                                                 |
| `schemeDirs`           | `base16-schemes`' themes    | Folders searched for `<slug>.yaml`, in order.                                      |
| `daemon.enable`        | `true`                      | Run `plywood daemon` at login.                                                     |
| `stylix.enable`        | whether Stylix is imported  | Feed the pinned theme to Stylix.                                                   |
| `renderedDir`          | `~/.cache/plywood/rendered` | Read-only. Where targets render, for includes in your own config.                  |

`appearance` must name a scheme for its polarity. `plywood polarity toggle`
switches to the scheme declared for the other one.

## Base24 schemes

The default `schemeDirs` is nixpkgs' `base16-schemes`, which ships only the
Base16 set. For Base24 schemes, add the upstream gallery:

```nix
programs.plywood.schemeDirs = [
  "${inputs.tinted-schemes}/base24"
  "${inputs.tinted-schemes}/base16"
];
```

with `inputs.tinted-schemes = { url = "github:tinted-theming/schemes"; flake = false; };`.

Base24 adds bright ANSI colors (`base10`..`base17`). Built-in templates use
them where the app has bright slots, and fall back to the Base16 colors for
Base16 schemes.

## Targets

Each built-in target has `targets.<name>.enable`. As in Stylix's
`autoEnable`, a target follows its program's Home Manager `enable` where
one exists. See [Built-in targets](targets.md).

`targets.custom.<name>` adds your own target. See
[Custom targets and templates](templates.md).

## Values for your own config

The module exposes the pinned theme for apps you configure in Nix. These
change at rebuild, not with previews.

- `config.lib.plywood.palette`: palette keys (`base00`..) as `#rrggbb`.
- `config.lib.plywood.polarity`: the pinned polarity.
- `config.lib.plywood.semantic`: semantic colors as `#rrggbb`, hues under
  `.hues`. See [Semantic colors](semantic-colors.md).
- `config.lib.plywood.fonts`: the pinned `{ name, package }` of each
  declared font role, `emoji`, and `sizes`.

Reading the palette with neither `stateFile` nor a declared scheme fails
evaluation.
