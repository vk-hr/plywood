//! Theme daemon.
//!
//! One process owns theme changes for the user: it serializes them, renders
//! targets, starts reloads, and tells subscribers. The CLI uses it when the
//! socket accepts a connection, and runs the engine itself otherwise.

use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use crate::engine::{self, Request};
use crate::ipc::{self, ApplyResult, Call, Change, Message, PinResult, Reply};
use crate::manifest::Manifest;
use crate::{Error, Result, io_error};

struct State {
    default_manifest: PathBuf,
    busy: Mutex<()>,
    subscribers: Mutex<Vec<(u64, UnixStream)>>,
    next_sub: AtomicU64,
    stop: AtomicBool,
}

/// Listens until a client sends `shutdown`, or the process is killed.
pub fn run(manifest_path: &Path) -> Result<()> {
    // Fail at start on a bad manifest, before binding the socket.
    let _ = Manifest::load(manifest_path)?;
    let path = ipc::socket_path();
    let listener = bind(&path)?;
    let state = Arc::new(State {
        default_manifest: manifest_path.to_path_buf(),
        busy: Mutex::new(()),
        subscribers: Mutex::new(Vec::new()),
        next_sub: AtomicU64::new(1),
        stop: AtomicBool::new(false),
    });
    tracing::info!(socket = %path.display(), "daemon listening");
    let mut threads = Vec::new();
    loop {
        let (stream, _) = listener.accept().map_err(io_error(&path))?;
        if state.stop.load(Ordering::Acquire) {
            break;
        }
        let state = Arc::clone(&state);
        threads.push(std::thread::spawn(move || {
            if let Err(err) = serve(stream, &state) {
                tracing::warn!(error = %err, "client request failed");
            }
        }));
    }
    drop(listener);
    // Closing subscriber sockets unblocks their reads. Joining first would
    // wait for those reads, and the clients wait for this process to exit.
    {
        let mut subs = state
            .subscribers
            .lock()
            .unwrap_or_else(|err| err.into_inner());
        for (_, stream) in subs.drain(..) {
            let _ = stream.shutdown(std::net::Shutdown::Both);
        }
    }
    for thread in threads {
        let _ = thread.join();
    }
    let _ = std::fs::remove_file(&path);
    Ok(())
}

fn bind(path: &Path) -> Result<UnixListener> {
    if let Some(dir) = path.parent()
        && !dir.as_os_str().is_empty()
        && !dir.exists()
    {
        // Only a directory this call creates. Chmod of an existing parent
        // (`/tmp`, `$HOME`) would fail or, as root, strip the sticky bit.
        std::fs::create_dir_all(dir).map_err(io_error(dir))?;
        let mut perms = std::fs::metadata(dir).map_err(io_error(dir))?.permissions();
        perms.set_mode(0o700);
        std::fs::set_permissions(dir, perms).map_err(io_error(dir))?;
    }
    if path.exists() {
        match UnixStream::connect(path) {
            Ok(_) => return Err(Error::DaemonRunning),
            Err(err) if err.kind() == std::io::ErrorKind::ConnectionRefused => {
                let _ = std::fs::remove_file(path);
            }
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => {}
            Err(source) => {
                return Err(Error::Io {
                    path: path.to_path_buf(),
                    source,
                });
            }
        }
    }
    let listener = UnixListener::bind(path).map_err(io_error(path))?;
    let mut perms = std::fs::metadata(path)
        .map_err(io_error(path))?
        .permissions();
    perms.set_mode(0o600);
    std::fs::set_permissions(path, perms).map_err(io_error(path))?;
    Ok(listener)
}

fn serve(stream: UnixStream, state: &State) -> Result<()> {
    let _ = stream.set_read_timeout(Some(Duration::from_secs(30)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(30)));
    let mut reader = BufReader::new(stream.try_clone().map_err(io_error(&ipc::socket_path()))?);
    let mut line = String::new();
    let n = reader
        .read_line(&mut line)
        .map_err(io_error(&ipc::socket_path()))?;
    if n == 0 {
        return Ok(());
    }
    let message: Message = match serde_json::from_str(&line) {
        Ok(message) => message,
        Err(err) => {
            reply(&stream, 0, Err(err.to_string()))?;
            return Ok(());
        }
    };
    if matches!(message.call, Call::Shutdown) {
        state.stop.store(true, Ordering::Release);
        reply(
            &stream,
            message.id,
            Ok(serde_json::json!({"stopped": true})),
        )?;
        // Unblock `accept` so the loop can see the flag.
        let _ = UnixStream::connect(ipc::socket_path());
        return Ok(());
    }
    if matches!(message.call, Call::Subscribe) {
        return subscribe(stream, message, state);
    }
    let outcome = {
        let _guard = state.busy.lock().unwrap_or_else(|err| err.into_inner());
        dispatch(state, &message)
    };
    let change = outcome.as_ref().ok().and_then(|done| done.change.clone());
    reply(
        &stream,
        message.id,
        outcome
            .map(|done| done.result)
            .map_err(|err| err.to_string()),
    )?;
    if let Some(change) = change {
        notify(state, &change);
    }
    Ok(())
}

struct Done {
    result: serde_json::Value,
    change: Option<Change>,
}

fn dispatch(state: &State, message: &Message) -> Result<Done> {
    let path = message
        .manifest
        .as_deref()
        .unwrap_or(state.default_manifest.as_path());
    let manifest = Manifest::load(path)?;
    if matches!(message.call, Call::Pin) {
        let (theme, changed) = engine::pin(&manifest)?;
        let result = serde_json::to_value(PinResult {
            scheme: theme.scheme,
            path: manifest.state_path.display().to_string(),
            changed,
        })
        .expect("pin result serializes");
        return Ok(Done {
            result,
            change: None,
        });
    }
    let request = ipc::request_of(&message.call)?;
    let outcome = engine::apply(&manifest, &request)?;
    let change = ipc::change_of(&outcome);
    let result = apply_value(&request, &outcome, manifest.targets.len());
    Ok(Done {
        result,
        change: Some(change),
    })
}

fn apply_value(request: &Request, outcome: &engine::Outcome, total: usize) -> serde_json::Value {
    let report: ApplyResult = ipc::apply_result(request, outcome, total);
    serde_json::to_value(report).expect("apply result serializes")
}

fn subscribe(stream: UnixStream, message: Message, state: &State) -> Result<()> {
    // `serve` set a 30s read timeout for the request line. A subscriber
    // waits until the client disconnects, so that timeout must not stay.
    // `O_NONBLOCK` is shared by `dup`, so event writes use a send timeout
    // instead of making the subscriber's read return `WouldBlock`.
    let _ = stream.set_read_timeout(None);
    let id = state.next_sub.fetch_add(1, Ordering::Relaxed);
    let writer = stream.try_clone().map_err(io_error(&ipc::socket_path()))?;
    let _ = writer.set_write_timeout(Some(Duration::from_millis(200)));
    state
        .subscribers
        .lock()
        .unwrap_or_else(|err| err.into_inner())
        .push((id, writer));
    reply(
        &stream,
        message.id,
        Ok(serde_json::json!({"subscribed": true})),
    )?;
    let mut reader = BufReader::new(stream);
    let mut sink = String::new();
    while reader.read_line(&mut sink).is_ok_and(|n| n > 0) {
        sink.clear();
    }
    state
        .subscribers
        .lock()
        .unwrap_or_else(|err| err.into_inner())
        .retain(|(sub, _)| *sub != id);
    Ok(())
}

fn notify(state: &State, change: &Change) {
    let Ok(line) = serde_json::to_string(change) else {
        return;
    };
    let line = line + "\n";
    let mut subs = state
        .subscribers
        .lock()
        .unwrap_or_else(|err| err.into_inner());
    subs.retain_mut(|(_, stream)| write_all(stream, line.as_bytes()));
}

fn write_all(stream: &mut UnixStream, mut bytes: &[u8]) -> bool {
    while !bytes.is_empty() {
        match stream.write(bytes) {
            Ok(0) => return false,
            Ok(n) => bytes = &bytes[n..],
            Err(err) if err.kind() == std::io::ErrorKind::Interrupted => {}
            Err(_) => return false,
        }
    }
    true
}

fn reply(
    mut stream: &UnixStream,
    id: u64,
    result: std::result::Result<serde_json::Value, String>,
) -> Result<()> {
    let reply = match result {
        Ok(result) => Reply {
            id,
            ok: true,
            error: None,
            result: Some(result),
        },
        Err(error) => Reply {
            id,
            ok: false,
            error: Some(error),
            result: None,
        },
    };
    serde_json::to_writer(&mut stream, &reply).map_err(|source| Error::Json {
        path: ipc::socket_path(),
        source,
    })?;
    stream
        .write_all(b"\n")
        .map_err(io_error(&ipc::socket_path()))
}
