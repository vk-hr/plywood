# Development

Plywood needs Nix with flakes. The dev shell provides Rust, `mdbook`,
`nixfmt`, `oxfmt`, and `pre-commit`.

```sh
direnv allow               # or: nix develop
pre-commit install         # format and lint on commit
cargo build
cargo test --workspace
nix build                  # the package, with its tests
nix build .#docs           # this book, into result/
nix flake check            # package, module evaluation tests, docs
nix run . -- --help
```

Flakes ignore untracked files, so `git add` new files before running
`nix` commands.

## Layout

| Path                   | Contents                                                     |
| ---------------------- | ------------------------------------------------------------ |
| `crates/plywood-core/` | The library: schemes, state, rendering, targets, daemon, IPC |
| `crates/plywood/`      | The `plywood` binary, a thin CLI                             |
| `targets/<name>/`      | Per-app Nix wiring (`hm.nix`, `nixos.nix`) and templates     |
| `nix/`                 | Package, Home Manager and NixOS modules, tests               |
| `docs/`                | This book                                                    |

## Checks before a commit

```sh
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
nix flake check
```

The pre-commit hook formats staged Nix, Rust, Markdown, JSON, YAML, and
TOML files, lints Rust with Clippy, and checks whitespace and file syntax.
If a formatter changes a file, review and stage the change, then commit
again.

## Writing the book

```sh
mdbook serve docs --open
```

Pushes to `main` publish the book to GitHub Pages.
