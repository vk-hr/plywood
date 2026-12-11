//! Core library for Plywood, the live theming engine for NixOS and Home Manager.
//!
//! This crate holds the domain model and engine pieces. The `plywood` binary
//! is a thin CLI over it. See `docs/concept.md` for the product design.

pub mod daemon;
pub mod engine;
pub mod fonts;
pub mod ipc;
pub mod manifest;
pub mod reload;
pub mod render;
pub mod scheme;
pub mod semantic;
pub mod state;
pub mod target;

use std::fs::{self, File};
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use scheme::Polarity;

/// Errors returned by Plywood operations.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("{}: {source}", path.display())]
    Io { path: PathBuf, source: io::Error },

    #[error("{}: invalid JSON: {source}", path.display())]
    Json {
        path: PathBuf,
        source: serde_json::Error,
    },

    #[error("{}: invalid YAML: {message}", path.display())]
    Yaml { path: PathBuf, message: String },

    #[error("{origin}: invalid scheme: {reason}")]
    InvalidScheme { origin: String, reason: String },

    #[error("scheme `{name}` not found in: {dirs}")]
    SchemeNotFound { name: String, dirs: String },

    #[error("{}: invalid manifest: {reason}", path.display())]
    InvalidManifest { path: PathBuf, reason: String },

    #[error("the manifest declares no {0} scheme under `appearance`")]
    MissingAppearance(Polarity),

    #[error("unknown built-in target `{0}`; set `template` for a custom target")]
    UnknownTarget(String),

    #[error("target `{target}`: {reason}")]
    Target { target: String, reason: String },

    #[error("{}: unsupported version {version}", path.display())]
    UnsupportedVersion { path: PathBuf, version: u64 },

    #[error("state folder {} does not exist; create it in your config repo", dir.display())]
    StateDirMissing { dir: PathBuf },

    #[error("could not start reload `{command}`: {source}")]
    Reload { command: String, source: io::Error },

    #[error("wallpaper path `{path}`: {reason}")]
    Wallpaper { path: String, reason: &'static str },

    #[error("a plywood daemon is already running")]
    DaemonRunning,

    #[error("ipc: {0}")]
    Ipc(String),

    #[error("no {0} font is declared; set `programs.plywood.fonts.{0}`")]
    FontRoleNotDeclared(fonts::Role),

    #[error("font `{0}` is not a candidate; add it to `programs.plywood.fonts.candidates`")]
    FontNotCandidate(String),
}

/// Result alias for Plywood operations.
pub type Result<T, E = Error> = std::result::Result<T, E>;

pub(crate) fn io_error(path: &Path) -> impl FnOnce(io::Error) -> Error + '_ {
    move |source| Error::Io {
        path: path.to_path_buf(),
        source,
    }
}

/// Writes `bytes` to `path` atomically: a temp file in the same directory,
/// then `rename`. Creates missing parent directories.
pub fn write_atomic(path: &Path, bytes: &[u8]) -> Result<()> {
    let dir = match path.parent() {
        Some(dir) if !dir.as_os_str().is_empty() => dir,
        _ => Path::new("."),
    };
    fs::create_dir_all(dir).map_err(io_error(dir))?;
    let name = path.file_name().map_or_else(
        || "plywood".into(),
        |name| name.to_string_lossy().into_owned(),
    );
    // pid + counter: unique across processes and across calls in one process.
    static NEXT: AtomicU64 = AtomicU64::new(0);
    let n = NEXT.fetch_add(1, Ordering::Relaxed);
    let tmp = dir.join(format!(".{name}.{}.{n}.tmp", std::process::id()));
    let result = File::create(&tmp)
        .and_then(|mut file| {
            file.write_all(bytes)?;
            file.sync_all()
        })
        .and_then(|()| fs::rename(&tmp, path));
    if let Err(source) = result {
        let _ = fs::remove_file(&tmp);
        return Err(Error::Io {
            path: path.to_path_buf(),
            source,
        });
    }
    Ok(())
}

/// Checks the `version` field before full parsing, so a newer file reports
/// its version instead of an unknown-field error.
pub(crate) fn check_version(json: &str, path: &Path, expected: u32) -> Result<()> {
    #[derive(serde::Deserialize)]
    struct Header {
        version: u64,
    }
    let header: Header = serde_json::from_str(json).map_err(|source| Error::Json {
        path: path.to_path_buf(),
        source,
    })?;
    if header.version != u64::from(expected) {
        return Err(Error::UnsupportedVersion {
            path: path.to_path_buf(),
            version: header.version,
        });
    }
    Ok(())
}

/// Resolves an XDG base directory: `$<var>`, else `$HOME/<fallback>`.
pub(crate) fn xdg_dir(var: &str, fallback: &str) -> Option<PathBuf> {
    std::env::var_os(var)
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(fallback)))
}

#[cfg(test)]
pub(crate) mod testutil {
    use std::path::PathBuf;

    /// Creates a fresh, empty directory under the system temp dir.
    pub fn temp_dir(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("plywood-core-{}-{name}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).expect("create temp dir");
        dir
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn write_atomic_creates_parents_and_replaces() {
        let dir = testutil::temp_dir("atomic");
        let path = dir.join("nested/out.txt");
        write_atomic(&path, b"one").unwrap();
        write_atomic(&path, b"two").unwrap();
        assert_eq!(fs::read_to_string(&path).unwrap(), "two");
        let leftovers: Vec<_> = fs::read_dir(dir.join("nested"))
            .unwrap()
            .map(|entry| entry.unwrap().file_name())
            .collect();
        assert_eq!(leftovers, ["out.txt"]);
    }
}
