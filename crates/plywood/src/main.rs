//! `plywood` command-line entry point. Every layer is a subcommand.

use std::fmt;
use std::io::{self, Write};
use std::path::PathBuf;
use std::process::{self, ExitCode};

use clap::{Parser, Subcommand, ValueEnum};
use plywood_core::engine::{self, Request, Source};
use plywood_core::manifest::Manifest;
use plywood_core::scheme::{self, Polarity};
use plywood_core::state::ThemeState;
use plywood_core::target::TemplateSource;
use plywood_core::{Error, Result};
use tracing_subscriber::EnvFilter;
use tracing_subscriber::filter::LevelFilter;

/// Like `println!`, but a closed pipe (`plywood scheme list | head`) ends
/// the process quietly instead of panicking.
macro_rules! outln {
    ($($arg:tt)*) => {
        write_stdout(format_args!("{}\n", format_args!($($arg)*)))
    };
}

fn write_stdout(args: fmt::Arguments) {
    match io::stdout().lock().write_fmt(args) {
        Ok(()) => {}
        Err(err) if err.kind() == io::ErrorKind::BrokenPipe => process::exit(0),
        Err(err) => {
            eprintln!("plywood: stdout: {err}");
            process::exit(1);
        }
    }
}

/// Live theming daemon and CLI for NixOS and Home Manager.
#[derive(Debug, Parser)]
#[command(version, about, long_about = None, propagate_version = true)]
struct Cli {
    /// Manifest path [default: $XDG_CONFIG_HOME/plywood/manifest.json].
    #[arg(long, global = true, env = "PLYWOOD_MANIFEST", value_name = "PATH")]
    manifest: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Preview a scheme: render targets and reload apps. No rebuild needed.
    Apply {
        /// Scheme slug or path. When omitted, re-applies the state on screen.
        scheme: Option<String>,
    },
    /// Preview the other polarity.
    Polarity {
        #[command(subcommand)]
        action: PolarityAction,
    },
    /// Write the state on screen to the repo state file. The next rebuild
    /// pins it.
    Pin,
    /// Drop the preview and apply the state pinned by this generation.
    Reset,
    /// Show the state on screen and where it comes from.
    Status {
        /// Print the state as JSON.
        #[arg(long)]
        json: bool,
    },
    /// Inspect available schemes.
    Scheme {
        #[command(subcommand)]
        action: SchemeAction,
    },
    /// Inspect enabled targets.
    Target {
        #[command(subcommand)]
        action: TargetAction,
    },
    /// Run the theme daemon.
    Daemon,
    /// Talk to a running daemon.
    Ipc {
        #[command(subcommand)]
        action: IpcAction,
    },
}

#[derive(Debug, Subcommand)]
enum PolarityAction {
    /// Switch to the declared scheme for the other polarity.
    Toggle,
    /// Switch to the declared scheme for a polarity.
    Set { polarity: PolarityArg },
}

#[derive(Clone, Copy, Debug, ValueEnum)]
enum PolarityArg {
    Dark,
    Light,
}

impl From<PolarityArg> for Polarity {
    fn from(arg: PolarityArg) -> Self {
        match arg {
            PolarityArg::Dark => Self::Dark,
            PolarityArg::Light => Self::Light,
        }
    }
}

#[derive(Debug, Subcommand)]
enum SchemeAction {
    /// List scheme slugs from the manifest's scheme directories.
    List,
}

#[derive(Debug, Subcommand)]
enum TargetAction {
    /// List enabled targets with their output files and reload commands.
    List,
}

#[derive(Debug, Subcommand)]
enum IpcAction {
    /// Send one JSON request and print the reply.
    Send { request: String },
    /// Print theme change events as they happen.
    Subscribe,
}

fn main() -> ExitCode {
    init_tracing();
    let cli = Cli::parse();
    match run(cli) {
        Ok(code) => code,
        Err(err) => {
            eprintln!("plywood: {err}");
            ExitCode::FAILURE
        }
    }
}

fn run(cli: Cli) -> Result<ExitCode> {
    tracing::debug!(command = ?cli.command, "dispatching");
    let request = match cli.command {
        Command::Apply { scheme } => scheme.map_or(Request::Current, Request::Scheme),
        Command::Polarity {
            action: PolarityAction::Toggle,
        } => Request::TogglePolarity,
        Command::Polarity {
            action: PolarityAction::Set { polarity },
        } => Request::SetPolarity(polarity.into()),
        Command::Reset => Request::Reset,
        Command::Pin => return pin(&load_manifest(cli.manifest)?),
        Command::Status { json } => return status(&load_manifest(cli.manifest)?, json),
        Command::Scheme {
            action: SchemeAction::List,
        } => {
            let manifest = load_manifest(cli.manifest)?;
            for slug in scheme::list(&manifest.scheme_dirs)? {
                outln!("{slug}");
            }
            return Ok(ExitCode::SUCCESS);
        }
        Command::Target {
            action: TargetAction::List,
        } => return list_targets(&load_manifest(cli.manifest)?),
        Command::Daemon => return Err(Error::NotImplemented("daemon")),
        Command::Ipc {
            action: IpcAction::Send { .. },
        } => return Err(Error::NotImplemented("ipc send")),
        Command::Ipc {
            action: IpcAction::Subscribe,
        } => return Err(Error::NotImplemented("ipc subscribe")),
    };
    apply(&load_manifest(cli.manifest)?, &request)
}

fn load_manifest(path: Option<PathBuf>) -> Result<Manifest> {
    let path = path
        .or_else(Manifest::default_path)
        .unwrap_or_else(|| PathBuf::from("manifest.json"));
    Manifest::load(&path)
}

fn apply(manifest: &Manifest, request: &Request) -> Result<ExitCode> {
    let outcome = engine::apply(manifest, request)?;
    let total = manifest.targets.len();
    outln!(
        "applied {} ({}, {}): updated {}/{total} targets, started {} reloads",
        outcome.state.scheme,
        outcome.state.polarity,
        outcome.source,
        outcome.updated.len(),
        outcome.reloads_started,
    );
    for err in &outcome.failures {
        eprintln!("plywood: {err}");
    }
    Ok(if outcome.failures.is_empty() {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    })
}

fn pin(manifest: &Manifest) -> Result<ExitCode> {
    let (state, changed) = engine::pin(manifest)?;
    let path = manifest.state_path.display();
    if changed {
        outln!(
            "pinned {} to {path}; rebuild to make it part of the generation",
            state.scheme
        );
    } else {
        outln!("{path} already holds {}", state.scheme);
    }
    Ok(ExitCode::SUCCESS)
}

fn status(manifest: &Manifest, json: bool) -> Result<ExitCode> {
    let current = engine::current_state(manifest)?;
    let state = &current.state;
    if json {
        write_stdout(format_args!("{}", state.to_json()));
        return Ok(ExitCode::SUCCESS);
    }
    outln!("scheme:   {} ({})", state.scheme, state.name);
    outln!("polarity: {}", state.polarity);
    outln!("system:   {}", state.system.as_str());
    let source = match (current.source, &manifest.pinned_state) {
        (Source::Preview, _) => format!(
            "preview at {} (`plywood pin` keeps it, `plywood reset` drops it)",
            manifest.preview_path().display()
        ),
        (Source::Pinned, Some(path)) => format!("pinned by this generation ({})", path.display()),
        _ => "declared appearance".to_string(),
    };
    outln!("source:   {source}");
    let repo = match ThemeState::load(&manifest.state_path) {
        Ok(Some(saved)) if saved == *state => "holds this state",
        Ok(Some(_)) => "holds another state",
        Ok(None) => "not written yet",
        Err(_) => "unreadable",
    };
    outln!("repo:     {} ({repo})", manifest.state_path.display());
    outln!("rendered: {}", manifest.rendered_dir().display());
    let names: Vec<_> = manifest.targets.iter().map(|t| t.name.as_str()).collect();
    outln!("targets:  {}", names.join(", "));
    Ok(ExitCode::SUCCESS)
}

fn list_targets(manifest: &Manifest) -> Result<ExitCode> {
    for target in manifest.targets()? {
        let template = match &target.template {
            TemplateSource::Builtin(_) => "built-in".to_string(),
            TemplateSource::File(path) => path.display().to_string(),
        };
        let reload = if target.reload.is_empty() {
            "-".to_string()
        } else {
            target.reload.join(" ")
        };
        outln!(
            "{}\t{}\t{template}\treload: {reload}",
            target.name,
            target.output.display()
        );
    }
    Ok(ExitCode::SUCCESS)
}

/// Logs to stderr. `RUST_LOG` overrides the default `warn` level.
fn init_tracing() {
    let filter = EnvFilter::builder()
        .with_default_directive(LevelFilter::WARN.into())
        .from_env_lossy();
    tracing_subscriber::fmt()
        .with_env_filter(filter)
        .with_writer(std::io::stderr)
        .init();
}

#[cfg(test)]
mod tests {
    use super::*;
    use clap::CommandFactory;

    #[test]
    fn cli_definition_is_valid() {
        Cli::command().debug_assert();
    }

    #[test]
    fn parses_every_layer() {
        for args in [
            &["apply", "gruvbox-dark-hard"][..],
            &["apply"],
            &["polarity", "toggle"],
            &["polarity", "set", "light"],
            &["pin"],
            &["reset"],
            &["status", "--json"],
            &["scheme", "list"],
            &["target", "list"],
            &["daemon"],
            &["ipc", "send", "{}"],
            &["ipc", "subscribe"],
            &["--manifest", "m.json", "status"],
        ] {
            let argv = std::iter::once("plywood").chain(args.iter().copied());
            assert!(Cli::try_parse_from(argv).is_ok(), "{args:?}");
        }
        assert!(Cli::try_parse_from(["plywood", "polarity", "set", "ink"]).is_err());
    }
}
