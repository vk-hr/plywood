//! CLI stdout.
//!
//! A closed pipe (`plywood scheme list | head`) is a successful exit, not a
//! failure. Rust ignores `SIGPIPE`, so the write returns `BrokenPipe` instead
//! of killing the process. Callers propagate that error; `main` maps it to
//! exit 0. A broken pipe on any other file stays a failure. Logs stay on stderr.

use std::io;

use plywood_core::Error as CoreError;

/// A CLI failure: a core error, or a write to stdout.
#[derive(Debug, thiserror::Error)]
pub(crate) enum Error {
    #[error(transparent)]
    Core(#[from] CoreError),

    #[error("stdout: {0}")]
    Stdout(#[from] io::Error),
}

pub(crate) type Result<T> = std::result::Result<T, Error>;

impl Error {
    /// The reader closed stdout. That ends output; it is not a failure.
    pub fn is_broken_pipe(&self) -> bool {
        matches!(self, Self::Stdout(err) if err.kind() == io::ErrorKind::BrokenPipe)
    }
}

#[cfg(test)]
mod tests {
    use std::io;
    use std::path::PathBuf;

    use super::*;

    #[test]
    fn closed_stdout_is_a_broken_pipe() {
        let err = Error::from(io::Error::new(io::ErrorKind::BrokenPipe, "closed"));
        assert!(err.is_broken_pipe());
    }

    #[test]
    fn other_stdout_errors_stay_errors() {
        let err = Error::from(io::Error::new(io::ErrorKind::PermissionDenied, "denied"));
        assert!(!err.is_broken_pipe());
        assert_eq!(err.to_string(), "stdout: denied");
    }

    #[test]
    fn a_core_broken_pipe_stays_a_failure() {
        let err = Error::from(CoreError::Io {
            path: PathBuf::from("/run/plywood/daemon.sock"),
            source: io::Error::new(io::ErrorKind::BrokenPipe, "socket"),
        });
        assert!(!err.is_broken_pipe());
    }
}
