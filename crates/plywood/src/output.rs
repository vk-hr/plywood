//! CLI stdout. A closed pipe (`plywood scheme list | head`) exits quietly
//! instead of panicking. Logs stay on stderr.

use std::fmt;
use std::io::{self, Write};
use std::process;

pub fn write_stdout(args: fmt::Arguments) {
    match io::stdout().lock().write_fmt(args) {
        Ok(()) => {}
        Err(err) if err.kind() == io::ErrorKind::BrokenPipe => process::exit(0),
        Err(err) => {
            eprintln!("plywood: stdout: {err}");
            process::exit(1);
        }
    }
}

#[macro_export]
macro_rules! outln {
    ($($arg:tt)*) => {
        $crate::output::write_stdout(format_args!("{}\n", format_args!($($arg)*)))
    };
}
