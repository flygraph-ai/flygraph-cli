mod args;
mod exec;
mod format;

use std::fs::File;
use std::io::{Read, Write};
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
    let mut bytes = [0u8; 16];
    fill_random(&mut bytes);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    format_uuid(&bytes)
}

fn fill_random(bytes: &mut [u8; 16]) {
    if read_urandom(bytes) {
        return;
    }
    fallback_entropy(bytes);
}

fn read_urandom(bytes: &mut [u8; 16]) -> bool {
    let Ok(mut file) = File::open("/dev/urandom") else {
        return false;
    };
    file.read_exact(bytes).is_ok()
}

fn fallback_entropy(bytes: &mut [u8; 16]) {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let mix = nanos ^ u128::from(std::process::id());
    bytes.copy_from_slice(&mix.to_le_bytes());
}

fn format_uuid(bytes: &[u8; 16]) -> String {
    format!(
        "{:02x}{:02x}{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}{:02x}{:02x}{:02x}{:02x}",
        bytes[0],
        bytes[1],
        bytes[2],
        bytes[3],
        bytes[4],
        bytes[5],
        bytes[6],
        bytes[7],
        bytes[8],
        bytes[9],
        bytes[10],
        bytes[11],
        bytes[12],
        bytes[13],
        bytes[14],
        bytes[15]
    )
}
