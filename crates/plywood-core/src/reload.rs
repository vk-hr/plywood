//! Live-reload actions.
//!
//! Starts each target's reload argv without waiting for it, so a slow or
//! hung app never blocks `apply`. The daemon will reap children later; for
//! now the short-lived CLI exits and leaves them to init.

use std::process::{Command, Stdio};

use crate::{Error, Result};

/// Starts `argv` in the background. An empty argv does nothing.
pub fn spawn(argv: &[String]) -> Result<()> {
    let Some((program, args)) = argv.split_first() else {
        return Ok(());
    };
    Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map(drop)
        .map_err(|source| Error::Reload {
            command: argv.join(" "),
            source,
        })
}
