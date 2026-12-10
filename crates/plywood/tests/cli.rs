use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};
use std::time::{Duration, Instant};

const DARK: &str = r##"system: "base16"
name: "Test Dark"
author: "plywood"
variant: "dark"
palette:
  base00: "#1d2021"
  base01: "#3c3836"
  base02: "#504945"
  base03: "#665c54"
  base04: "#bdae93"
  base05: "#d5c4a1"
  base06: "#ebdbb2"
  base07: "#fbf1c7"
  base08: "#fb4934"
  base09: "#fe8019"
  base0A: "#fabd2f"
  base0B: "#b8bb26"
  base0C: "#8ec07c"
  base0D: "#83a598"
  base0E: "#d3869b"
  base0F: "#d65d0e"
"##;

/// A temp workspace with two schemes and a manifest for all built-ins.
struct Fixture {
    dir: PathBuf,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("plywood-cli-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(dir.join("schemes")).unwrap();
        fs::write(dir.join("schemes/test-dark.yaml"), DARK).unwrap();
        let light = DARK
            .replace("Test Dark", "Test Light")
            .replace("\"dark\"", "\"light\"")
            .replace("#1d2021", "#f9f5d7");
        fs::write(dir.join("schemes/test-light.yaml"), light).unwrap();
        let manifest = format!(
            r#"{{
              "version": 1,
              "statePath": "config-repo/plywood/theme-state.json",
              "renderedDir": "rendered",
              "schemeDirs": ["schemes"],
              "appearance": {{ "polarity": "dark", "dark": "test-dark", "light": "test-light" }},
              "targets": [
                {{ "name": "kitty", "reload": ["touch", "{}"] }},
                {{ "name": "btop", "reload": [] }},
                {{ "name": "palette-json" }}
              ]
            }}"#,
            dir.join("reloaded").display()
        );
        fs::write(dir.join("manifest.json"), manifest).unwrap();
        Self { dir }
    }

    fn run(&self, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_plywood"))
            .arg("--manifest")
            .arg(self.dir.join("manifest.json"))
            .args(args)
            .output()
            .expect("run plywood")
    }

    fn ok(&self, args: &[&str]) -> String {
        let out = self.run(args);
        assert!(
            out.status.success(),
            "{args:?} failed: {}",
            String::from_utf8_lossy(&out.stderr)
        );
        String::from_utf8(out.stdout).unwrap()
    }

    fn read(&self, path: &str) -> String {
        fs::read_to_string(self.dir.join(path)).unwrap()
    }
}

fn wait_for(path: &Path) -> bool {
    let deadline = Instant::now() + Duration::from_secs(5);
    while Instant::now() < deadline {
        if path.exists() {
            return true;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    false
}

#[test]
fn version_flag_prints_version() {
    let out = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--version")
        .output()
        .unwrap();
    assert!(out.status.success());
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert_eq!(
        stdout.trim(),
        format!("plywood {}", env!("CARGO_PKG_VERSION"))
    );
}

#[test]
fn apply_seeds_declared_appearance_and_toggles() {
    let fx = Fixture::new("apply");
    let status = fx.ok(&["status"]);
    assert!(status.contains("not written yet"), "{status}");

    let out = fx.ok(&["apply"]);
    assert!(
        out.contains("applied test-dark (dark): rendered 3/3"),
        "{out}"
    );
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #1d2021")
    );
    assert!(
        fx.read("rendered/btop.theme")
            .contains(r##"theme[main_bg]="#1d2021""##)
    );
    assert!(
        fx.read("rendered/palette.json")
            .contains(r##""base0A": "#fabd2f""##)
    );
    assert!(
        wait_for(&fx.dir.join("reloaded")),
        "kitty reload did not run"
    );

    let state = fx.read("config-repo/plywood/theme-state.json");
    assert!(state.contains(r#""polarity": "dark""#), "{state}");
    assert!(state.contains(r#""base00": "1d2021""#), "{state}");

    fx.ok(&["polarity", "toggle"]);
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #f9f5d7")
    );
    assert!(fx.ok(&["status"]).contains("polarity: light"));

    fx.ok(&["apply", "test-dark"]);
    assert!(
        fx.ok(&["status", "--json"])
            .contains(r#""scheme": "test-dark""#)
    );
    fx.ok(&["polarity", "set", "light"]);
    assert!(
        fx.ok(&["status"])
            .contains("scheme:   test-light (Test Light)")
    );
}

#[test]
fn lists_schemes_and_targets() {
    let fx = Fixture::new("list");
    assert_eq!(fx.ok(&["scheme", "list"]), "test-dark\ntest-light\n");
    let targets = fx.ok(&["target", "list"]);
    assert!(targets.contains("kitty.conf"), "{targets}");
    assert!(targets.contains("reload: touch"), "{targets}");
    assert!(targets.contains("btop\t"), "{targets}");
}

#[test]
fn unknown_scheme_fails_without_writing_state() {
    let fx = Fixture::new("unknown");
    let out = fx.run(&["apply", "nope"]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("scheme `nope` not found"));
    assert!(!fx.dir.join("config-repo/plywood/theme-state.json").exists());
}

#[test]
fn set_same_polarity_keeps_runtime_scheme() {
    let fx = Fixture::new("set-same");
    let custom = fx.dir.join("custom-dark.yaml");
    fs::write(&custom, DARK.replace("#1d2021", "#000000")).unwrap();
    fx.ok(&["apply", custom.to_str().unwrap()]);
    fx.ok(&["polarity", "set", "dark"]);
    assert!(fx.ok(&["status"]).contains("scheme:   custom-dark"));
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #000000")
    );
}

#[test]
fn broken_state_blocks_only_reapply() {
    let fx = Fixture::new("broken-state");
    let state = fx.dir.join("config-repo/plywood/theme-state.json");
    fs::create_dir_all(state.parent().unwrap()).unwrap();
    fs::write(&state, r#"{ "version": 1, "polarity": "ink" }"#).unwrap();
    assert!(!fx.run(&["apply"]).status.success());
    fx.ok(&["apply", "test-dark"]);
    assert!(
        fx.read("config-repo/plywood/theme-state.json")
            .contains("test-dark")
    );
}

#[test]
fn daemon_and_ipc_are_stubs() {
    let fx = Fixture::new("stubs");
    for args in [&["daemon"][..], &["ipc", "subscribe"]] {
        let out = fx.run(args);
        assert!(!out.status.success());
        assert!(String::from_utf8_lossy(&out.stderr).contains("not implemented"));
    }
}
