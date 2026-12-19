mod args;
mod exec;
mod format;

use std::io::Write;
use std::time::{SystemTime, UNIX_EPOCH};

use exec::{Runtime, run};

fn main() {
    let runtime = Runtime {
        clock: read_clock(),
        uuid: read_uuid(),
        env_db: std::env::var("FLYGRAPH_DB").ok(),
    };
    let argv: Vec<String> = std::env::args().skip(1).collect();
    let result = run(&argv, &runtime);
    emit(&result);
    std::process::exit(result.code);
}

fn emit(result: &exec::CliResult) {
    if result.code == 0 {
        let _ = write!(std::io::stdout(), "{}", result.stdout);
    } else {
        let _ = write!(std::io::stderr(), "{}", result.stderr);
    }
}

fn read_clock() -> i64 {
    match std::env::var("FLYGRAPH_TEST_CLOCK") {
        Ok(text) => args::parse_lean_i64(&text).unwrap_or_else(wall_clock),
        Err(_) => wall_clock(),
    }
}

fn wall_clock() -> i64 {
    match SystemTime::now().duration_since(UNIX_EPOCH) {
        Ok(duration) => i64::try_from(duration.as_secs()).unwrap_or(i64::MAX),
        Err(_) => 0,
    }
}

fn read_uuid() -> String {
    match std::env::var("FLYGRAPH_TEST_UUID") {
        Ok(text) => text,
        Err(_) => random_uuid(),
    }
}

fn random_uuid() -> String {
    flygraph_core::Uuid::new_v4().to_string()
}
