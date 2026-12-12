# CLI

```text
plywood [--manifest PATH] <COMMAND>
```

Every command reads the manifest Home Manager writes, at
`$XDG_CONFIG_HOME/plywood/manifest.json`. `--manifest` or
`$PLYWOOD_MANIFEST` picks another.

## Theme changes (previews)

| Command                              | Effect                                                |
| ------------------------------------ | ----------------------------------------------------- |
| `plywood apply <SCHEME>`             | Preview a scheme, by slug or `.yaml` path.            |
| `plywood apply`                      | Re-apply the theme on screen (re-render and reload).  |
| `plywood polarity toggle`            | Preview the declared scheme for the other polarity.   |
| `plywood polarity set <dark\|light>` | Preview the declared scheme for that polarity.        |
| `plywood font set <ROLE> <NAME>`     | Preview a font: `monospace`, `sansSerif`, or `serif`. |
| `plywood accent set <HUE>`           | Preview an accent hue.                                |
| `plywood wallpaper set <PATH>`       | Store a wallpaper path in the preview.                |
| `plywood wallpaper clear`            | Clear it.                                             |

`polarity set` to the polarity already on screen keeps a scheme you chose
at runtime. Scheme and polarity changes keep the fonts, accent, and
wallpaper. The other commands keep the scheme.

## Pinning

| Command         | Effect                                       |
| --------------- | -------------------------------------------- |
| `plywood pin`   | Write the theme on screen to `statePath`.    |
| `plywood reset` | Drop the preview and apply the pinned theme. |

## Inspection

| Command                   | Output                                       |
| ------------------------- | -------------------------------------------- |
| `plywood status [--json]` | The theme on screen and where it comes from. |
| `plywood scheme list`     | Schemes found in `schemeDirs`.               |
| `plywood font list`       | Declared fonts and candidates.               |
| `plywood target list`     | Enabled targets and their outputs.           |

`status` reports the source as `preview`, `pinned` (the generation's state
file), or `declared` (the generation pins `appearance`).

## Daemon and IPC

| Command                   | Effect                                              |
| ------------------------- | --------------------------------------------------- |
| `plywood daemon`          | Run the daemon (Home Manager starts it by default). |
| `plywood ipc send <JSON>` | Send one raw request and print the reply.           |
| `plywood ipc subscribe`   | Print change events until the daemon stops.         |

Theme changes go through the daemon when its socket accepts a connection,
and run directly otherwise. See [Daemon and IPC](ipc.md).

## Exit status

Commands exit non-zero when the change fails: an unknown scheme, a missing
repo folder for `pin`, or an invalid manifest. A target that fails to
render or reload prints a warning and does not fail the others.

## Keybinds

Theme commands return fast, since reloads are not awaited, so they suit
keybinds. For niri:

```kdl
binds {
    Mod+Shift+T { spawn "plywood" "polarity" "toggle"; }
}
```
