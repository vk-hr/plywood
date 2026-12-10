//! `plywood` command-line entry point. Every layer is a subcommand.

use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand, ValueEnum};
use plywood_core::engine::{self, Request};
use plywood_core::manifest::Manifest;
use plywood_core::scheme::{self, Polarity};
use plywood_core::target::TemplateSource;
use plywood_core::{Error, Result};
use tracing_subscriber::EnvFilter;
use tracing_subscriber::filter::LevelFilter;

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
    /// Apply a scheme: render targets, record state, and reload apps.
    Apply {
        /// Scheme slug or path. When omitted, re-applies the recorded state
        /// (or the declared appearance on first run).
        scheme: Option<String>,
    },
    /// Change the active polarity.
    Polarity {
        #[command(subcommand)]
        action: PolarityAction,
    },
    /// Show the recorded theme state.
    Status {
        /// Print the state file as JSON.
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
        Command::Status { json } => return status(&load_manifest(cli.manifest)?, json),
        Command::Scheme {
            action: SchemeAction::List,
        } => {
            let manifest = load_manifest(cli.manifest)?;
            for slug in scheme::list(&manifest.scheme_dirs)? {
                println!("{slug}");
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
    println!(
        "applied {} ({}): rendered {}/{total} targets, started {} reloads",
        outcome.state.scheme,
        outcome.state.polarity,
        outcome.rendered.len(),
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

fn status(manifest: &Manifest, json: bool) -> Result<ExitCode> {
    let state = engine::current_state(manifest)?;
    if json {
        let state = state.ok_or_else(|| Error::Io {
            path: manifest.state_path.clone(),
            source: std::io::ErrorKind::NotFound.into(),
        })?;
        print!("{}", state.to_json());
        return Ok(ExitCode::SUCCESS);
    }
    let path = manifest.state_path.display();
    match state {
        Some(state) => {
            println!("scheme:   {} ({})", state.scheme, state.name);
            println!("polarity: {}", state.polarity);
            println!("system:   {}", state.system.as_str());
            println!("state:    {path}");
        }
        None => {
            let declared = &manifest.appearance;
            println!("state:    {path} (not written yet; run `plywood apply`)");
            println!(
                "declared: {} {}",
                declared.polarity,
                declared.scheme_for(declared.polarity)?
            );
        }
    }
    println!("rendered: {}", manifest.rendered_dir().display());
    let names: Vec<_> = manifest.targets.iter().map(|t| t.name.as_str()).collect();
    println!("targets:  {}", names.join(", "));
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
        println!(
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
