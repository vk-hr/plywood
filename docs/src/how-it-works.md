# How Plywood works

## Pinned theme and previews

Each generation pins a theme. The pinned theme is the state file you set
in `stateFile`, copied into the Nix store. Without `stateFile`, the
generation pins the declared `appearance`.

Runtime changes are previews. `apply`, `polarity`, `font set`,
`accent set`, and `wallpaper` write a preview file to
`~/.local/state/plywood/preview.json`, outside your repo. The screen shows
the preview if there is one, else the pinned theme. An apply that lands on
the pinned theme removes the preview.

A preview lasts until one of these:

- `plywood reset` drops it.
- The next switch or boot applies the pinned theme.
- `plywood pin` writes it to your repo. The next rebuild then pins it.

So a reboot always starts with the pinned theme, and rolling back a
generation rolls back the theme.

## The repo state file

`plywood pin` writes the theme on screen to `statePath`, a file in a
writable checkout of your config. Only `pin` writes it (or every change,
with `autoPin`). An unchanged theme leaves the file untouched.

- Flakes ignore untracked files, so `git add` the state file once.
- Other machines see a pin only after you commit and pull it.
- Hosts that share a repo share one theme, unless each sets its own
  `statePath` and `stateFile`.

## Silent pin (`autoPin`)

```nix
programs.plywood.autoPin = true;
```

With `autoPin`, every theme change also writes the repo state file, so the
next rebuild pins it without `plywood pin`. A preview then survives a
reboot until that rebuild. The cost: any rebuild, even one for a package
update, pins whatever you previewed last.

`plywood reset` with `autoPin` writes the pinned theme back to the state
file, so a discarded preview is never pinned. With `autoPin` on, the
repo's folder must exist for every change, not only for `pin`.

## Rendering and reloading

On every change, Plywood:

1. Loads the scheme YAML from `schemeDirs`.
2. Builds the new state: scheme, polarity, palette, accent, fonts, and
   wallpaper.
3. Writes the preview (and the repo file, with `autoPin`). A failed write
   changes no rendered file.
4. Renders each target's template into `~/.cache/plywood/rendered/`, with
   atomic writes. Unchanged outputs are not rewritten.
5. Starts each changed target's reload command and does not wait for it.

One failing target does not block the others. Concurrent changes run one
at a time under a lock in the rendered folder.

Home Manager links or includes those rendered files once, so apps read
mutable files instead of read-only store paths.

## Activation

At every switch, Home Manager runs `plywood reset` (or `plywood apply`
with `autoPin`) with the generation's manifest. As a NixOS module, Home
Manager also activates at boot. Standalone Home Manager does not, so there
a `plywood-login` user service runs the same command at login.

Activation is not fatal: a failure prints a warning and the switch goes
on. It runs after Home Manager writes its dconf settings, because Home
Manager resets dconf keys an earlier generation set.

## The daemon

`programs.plywood.daemon.enable` (on by default) runs `plywood daemon` as
a user service. The daemon owns theme changes and notifies subscribers,
such as bars and shells. The CLI sends its changes through the daemon
when it is up, and runs the engine itself when it is not, so the daemon
is never required. See [Daemon and IPC](ipc.md).
