//! Client IPC protocol.
//!
//! Newline-delimited JSON over a Unix socket. The CLI sends requests here
//! when a daemon is listening, and runs the engine itself when it is not.
//! `PLYWOOD_SOCKET` overrides the socket path.

use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::Duration;

use serde::{Deserialize, Serialize};

use crate::engine::{Outcome, Request};
use crate::fonts::Role;
use crate::scheme::Polarity;
use crate::semantic::Hue;
use crate::{Error, Result, xdg_dir};

/// One request. `manifest` selects the file the daemon loads.
#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Message {
    pub id: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub manifest: Option<PathBuf>,
    #[serde(flatten)]
    pub call: Call,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(tag = "method", rename_all = "camelCase")]
pub enum Call {
    Apply {
        scheme: Option<String>,
    },
    Polarity {
        action: String,
        #[serde(default)]
        polarity: Option<String>,
    },
    Font {
        role: String,
        name: String,
    },
    Accent {
        hue: String,
    },
    Wallpaper {
        path: Option<String>,
    },
    Pin,
    Reset,
    Subscribe,
    Shutdown,
}

/// One reply. Change events are separate lines and have no `id`.
#[derive(Debug, Serialize, Deserialize)]
pub struct Reply {
    pub id: u64,
    pub ok: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub result: Option<serde_json::Value>,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ApplyResult {
    pub scheme: String,
    pub polarity: String,
    pub accent: String,
    pub source: String,
    pub updated: usize,
    pub total: usize,
    pub reloads_started: usize,
    pub failures: Vec<String>,
    /// The phrase `applied <what>:` prints, including the source.
    pub what: String,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PinResult {
    pub scheme: String,
    pub path: String,
    pub changed: bool,
}

/// A change subscribers receive after a successful apply.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Change {
    pub event: String,
    pub scheme: String,
    pub polarity: String,
    pub accent: String,
    pub source: String,
}

/// `$PLYWOOD_SOCKET`, else `$XDG_RUNTIME_DIR/plywood/daemon.sock`.
pub fn socket_path() -> PathBuf {
    if let Some(path) = std::env::var_os("PLYWOOD_SOCKET") {
        return PathBuf::from(path);
    }
    xdg_dir("XDG_RUNTIME_DIR", ".cache")
        .map(|dir| dir.join("plywood/daemon.sock"))
        .unwrap_or_else(|| PathBuf::from("/tmp/plywood-daemon.sock"))
}

pub fn apply_result(request: &Request, outcome: &Outcome, total: usize) -> ApplyResult {
    let source = outcome.source.to_string();
    let what = match request {
        Request::Font(role, name) => format!("{role} font {name} ({source})"),
        Request::Accent(hue) => format!("accent {hue} ({source})"),
        Request::Wallpaper(Some(path)) => format!("wallpaper {path} ({source})"),
        Request::Wallpaper(None) => format!("wallpaper cleared ({source})"),
        _ => format!(
            "{} ({}, {source})",
            outcome.state.scheme, outcome.state.polarity
        ),
    };
    ApplyResult {
        scheme: outcome.state.scheme.clone(),
        polarity: outcome.state.polarity.to_string(),
        accent: outcome
            .state
            .accent
            .map(|hue| hue.to_string())
            .unwrap_or_default(),
        source,
        updated: outcome.updated.len(),
        total,
        reloads_started: outcome.reloads_started,
        failures: outcome.failures.iter().map(|err| err.to_string()).collect(),
        what,
    }
}

pub fn change_of(outcome: &Outcome) -> Change {
    Change {
        event: "changed".into(),
        scheme: outcome.state.scheme.clone(),
        polarity: outcome.state.polarity.to_string(),
        accent: outcome
            .state
            .accent
            .map(|hue| hue.to_string())
            .unwrap_or_default(),
        source: outcome.source.to_string(),
    }
}

/// Turns an engine request into a call. Fails on a polarity or hue the
/// engine would not accept either.
pub fn call_of(request: &Request) -> Result<Call> {
    Ok(match request {
        Request::Current => Call::Apply { scheme: None },
        Request::Scheme(scheme) => Call::Apply {
            scheme: Some(scheme.clone()),
        },
        Request::TogglePolarity => Call::Polarity {
            action: "toggle".into(),
            polarity: None,
        },
        Request::SetPolarity(polarity) => Call::Polarity {
            action: "set".into(),
            polarity: Some(polarity.as_str().into()),
        },
        Request::Font(role, name) => Call::Font {
            role: role.as_str().into(),
            name: name.clone(),
        },
        Request::Accent(hue) => Call::Accent {
            hue: hue.as_str().into(),
        },
        Request::Wallpaper(path) => Call::Wallpaper { path: path.clone() },
        Request::Reset => Call::Reset,
    })
}

pub fn request_of(call: &Call) -> Result<Request> {
    match call {
        Call::Apply { scheme } => Ok(scheme.clone().map_or(Request::Current, Request::Scheme)),
        Call::Polarity { action, .. } if action == "toggle" => Ok(Request::TogglePolarity),
        Call::Polarity { action, polarity } if action == "set" => {
            let name = polarity.as_deref().unwrap_or("");
            let polarity = match name {
                "dark" => Polarity::Dark,
                "light" => Polarity::Light,
                _ => return Err(Error::Ipc(format!("unknown polarity `{name}`"))),
            };
            Ok(Request::SetPolarity(polarity))
        }
        Call::Font { role, name } => {
            let role = Role::parse(role)
                .ok_or_else(|| Error::Ipc(format!("unknown font role `{role}`")))?;
            Ok(Request::Font(role, name.clone()))
        }
        Call::Accent { hue } => {
            let hue =
                Hue::parse(hue).ok_or_else(|| Error::Ipc(format!("unknown accent `{hue}`")))?;
            Ok(Request::Accent(hue))
        }
        Call::Wallpaper { path } => Ok(Request::Wallpaper(path.clone())),
        Call::Reset => Ok(Request::Reset),
        other => Err(Error::Ipc(format!("not an engine request: {other:?}"))),
    }
}

/// Sends `call` and returns the reply. `Ok(None)` when no daemon is listening.
pub fn try_roundtrip(manifest: &Path, call: &Call) -> Result<Option<Reply>> {
    let path = socket_path();
    let stream = match UnixStream::connect(&path) {
        Ok(stream) => stream,
        Err(err)
            if err.kind() == std::io::ErrorKind::NotFound
                || err.kind() == std::io::ErrorKind::ConnectionRefused =>
        {
            return Ok(None);
        }
        Err(source) => {
            return Err(Error::Io { path, source });
        }
    };
    Ok(Some(exchange(stream, manifest, call)?))
}

/// Sends one JSON object. Fills in `id` and `manifest` when the object omits
/// them, so a script can send `{"method":"apply"}`.
pub fn send_raw(manifest: &Path, request: &str) -> Result<String> {
    let mut value: serde_json::Value =
        serde_json::from_str(request).map_err(|err| Error::Ipc(err.to_string()))?;
    if let Some(object) = value.as_object_mut() {
        object
            .entry("manifest")
            .or_insert_with(|| manifest.display().to_string().into());
        object.entry("id").or_insert_with(|| serde_json::json!(1));
    }
    send_line(&value.to_string())
}

/// Sends one raw JSON object and returns the reply line. The daemon must be up.
pub fn send_line(line: &str) -> Result<String> {
    let path = socket_path();
    let mut stream = UnixStream::connect(&path).map_err(|source| Error::Io {
        path: path.clone(),
        source,
    })?;
    prepare(&stream)?;
    let mut text = line.trim().to_string();
    if !text.ends_with('\n') {
        text.push('\n');
    }
    stream
        .write_all(text.as_bytes())
        .map_err(|source| Error::Io {
            path: path.clone(),
            source,
        })?;
    read_reply_line(&stream, &path)
}

/// Subscribes and calls `on_line` for each line, including the ack.
/// A callback error stops the loop, so a closed stdout pipe ends the
/// subscription instead of spinning on a dead pipe.
pub fn each_line<E>(
    manifest: &Path,
    mut on_line: impl FnMut(&str) -> std::result::Result<(), E>,
) -> std::result::Result<(), E>
where
    E: From<Error>,
{
    let path = socket_path();
    let stream = UnixStream::connect(&path).map_err(|source| Error::Io {
        path: path.clone(),
        source,
    })?;
    prepare(&stream)?;
    let message = Message {
        id: 1,
        manifest: Some(manifest.to_path_buf()),
        call: Call::Subscribe,
    };
    write_json(&stream, &message, &path)?;
    let mut reader = BufReader::new(stream);
    // The handshake uses the 30s timeout. Events may be minutes apart.
    let mut saw_ack = false;
    loop {
        let mut line = String::new();
        let n = reader.read_line(&mut line).map_err(|source| Error::Io {
            path: path.clone(),
            source,
        })?;
        if n == 0 {
            break;
        }
        on_line(line.trim_end())?;
        if !saw_ack {
            saw_ack = true;
            let _ = reader.get_ref().set_read_timeout(None);
        }
    }
    Ok(())
}

fn exchange(stream: UnixStream, manifest: &Path, call: &Call) -> Result<Reply> {
    let path = socket_path();
    prepare(&stream)?;
    let message = Message {
        id: 1,
        manifest: Some(manifest.to_path_buf()),
        call: call.clone(),
    };
    write_json(&stream, &message, &path)?;
    let line = read_reply_line(&stream, &path)?;
    let reply: Reply =
        serde_json::from_str(&line).map_err(|source| Error::Json { path, source })?;
    if reply.ok {
        Ok(reply)
    } else {
        Err(Error::Ipc(
            reply.error.unwrap_or_else(|| "daemon failed".into()),
        ))
    }
}

fn prepare(stream: &UnixStream) -> Result<()> {
    let timeout = Some(Duration::from_secs(30));
    stream
        .set_read_timeout(timeout)
        .and_then(|()| stream.set_write_timeout(timeout))
        .map_err(|source| Error::Io {
            path: socket_path(),
            source,
        })
}

fn write_json(mut stream: &UnixStream, value: &impl Serialize, path: &Path) -> Result<()> {
    serde_json::to_writer(&mut stream, value).map_err(|source| Error::Json {
        path: path.to_path_buf(),
        source,
    })?;
    stream.write_all(b"\n").map_err(|source| Error::Io {
        path: path.to_path_buf(),
        source,
    })
}

fn read_reply_line(stream: &UnixStream, path: &Path) -> Result<String> {
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    let n = reader.read_line(&mut line).map_err(|source| Error::Io {
        path: path.to_path_buf(),
        source,
    })?;
    if n == 0 {
        return Err(Error::Ipc("daemon closed the connection".into()));
    }
    Ok(line)
}

impl Reply {
    pub fn parse<T: for<'de> Deserialize<'de>>(self, path: &Path) -> Result<T> {
        serde_json::from_value(self.result.unwrap_or(serde_json::Value::Null)).map_err(|source| {
            Error::Json {
                path: path.to_path_buf(),
                source,
            }
        })
    }
}
