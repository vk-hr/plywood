# Daemon and IPC

`plywood daemon` owns theme changes and notifies subscribers. Bars,
launchers, and desktop shells use it to change the theme and to follow
changes made elsewhere. With Home Manager, `daemon.enable` (on by default)
runs it as the `plywood` user service.

The daemon is optional. Clients that only change the theme can run the
`plywood` CLI, which uses the daemon when it is up.

## Socket

The socket is `$XDG_RUNTIME_DIR/plywood/daemon.sock`, or
`$PLYWOOD_SOCKET`. The protocol is newline-delimited JSON: one request per
line, one reply per line.

## Requests

```text
{"id":1,"manifest":"/home/me/.config/plywood/manifest.json","method":"apply","scheme":"nord"}
```

- `id` is any number. The reply echoes it.
- `manifest` is optional. Without it, the daemon uses its own.
- `method` selects the call. Its arguments sit next to it.

| Method      | Arguments                                          |
| ----------- | -------------------------------------------------- |
| `apply`     | `scheme` (optional; omit to re-apply)              |
| `polarity`  | `action`: `toggle` or `set`; `polarity` with `set` |
| `font`      | `role`, `name`                                     |
| `accent`    | `hue`                                              |
| `wallpaper` | `path` (omit or `null` to clear)                   |
| `pin`       |                                                    |
| `reset`     |                                                    |
| `subscribe` |                                                    |
| `shutdown`  |                                                    |

## Replies

```text
{"id":1,"ok":true,"result":{"scheme":"nord","polarity":"dark","accent":"blue","source":"preview","updated":12,"total":14,"reloadsStarted":9,"failures":[],"what":"nord (dark, preview)"}}
{"id":2,"ok":false,"error":"..."}
```

Theme changes return the scheme, polarity, accent, and source on screen,
with the counts of updated outputs and started reloads, any target
failures, and `what`, a short phrase for display. `pin` returns
`scheme`, `path`, and `changed` (false when the file already held that
theme).

## Events

After `subscribe` replies `{"subscribed":true}`, the connection receives
an event for every change, from any client:

```text
{"event":"changed","scheme":"nord","polarity":"dark","accent":"blue","source":"preview"}
```

`source` is `preview`, `pinned`, or `declared`. Re-read anything else you
need, such as the palette, from `plywood status --json` or a rendered file.

## From the shell

```sh
plywood ipc send '{"id":1,"method":"polarity","action":"toggle"}'
plywood ipc subscribe
```
