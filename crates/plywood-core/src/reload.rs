//! Live-reload actions.
//!
//! Starts each target's reload argv without waiting for it, so a slow or
//! hung app never blocks `apply`. A thread reaps the child, so a long-lived
//! daemon does not collect zombies. If this process exits first, init reaps
//! the child.

use std::process::{Command, Stdio};

use crate::{Error, Result};

/// Starts `argv` in the background. An empty argv does nothing.
pub fn spawn(argv: &[String]) -> Result<()> {
    let Some((program, args)) = argv.split_first() else {
        return Ok(());
    };
    let mut child = Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|source| Error::Reload {
            command: argv.join(" "),
            source,
        })?;
    let command = argv.join(" ");
    std::thread::Builder::new()
        .name("plywood-reload".into())
        .spawn(move || {
            let _ = child.wait();
        })
        .map_err(|source| Error::Reload { command, source })?;
    Ok(())
}
