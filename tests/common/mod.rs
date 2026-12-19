use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::OnceLock;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use flygraph_core::GraphStore;

const CORE: &str = include_str!("../flygraph-core.lean");
const CLI: &str = include_str!("../flygraph-cli.lean");
const TRACE: &str = include_str!("../flygraph-cli-trace.lean");
static TEMP_SEQ: AtomicU64 = AtomicU64::new(0);
static TRACE_BIN: OnceLock<PathBuf> = OnceLock::new();

#[derive(Clone, Debug)]
pub enum StoreSetup {
    Missing(String),
    Corrupt(String, String),
    Init(String, i64),
}

#[derive(Clone, Debug)]
pub struct CliCommand {
    pub clock: i64,
    pub uuid: String,
    pub env_db: Option<String>,
    pub argv: Vec<String>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct CliTraceOutput {
    pub exit_code: u8,
    pub stdout: String,
    pub stderr: String,
}

pub struct TempDir(PathBuf);

impl TempDir {
    pub fn new() -> Self {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("clock")
            .as_nanos();
        let seq = TEMP_SEQ.fetch_add(1, Ordering::Relaxed);
        let dir = std::env::temp_dir().join(format!(
            "flygraph-cli-{}-{}-{}",
            std::process::id(),
            nanos,
            seq
        ));
        fs::create_dir_all(&dir).expect("create temp dir");
        TempDir(dir)
    }

    pub fn path(&self) -> &Path {
        &self.0
    }
}

impl Default for TempDir {
    fn default() -> Self {
        Self::new()
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub struct CliTraceClient;

impl CliTraceClient {
    pub fn run(setups: &[StoreSetup], commands: &[CliCommand]) -> Vec<CliTraceOutput> {
        let payload = encode_trace(setups, commands);
        let decoded = invoke_trace_bin(&payload);
        assert_ne!(decoded, "decode-error", "trace stdin was not valid hex");
        assert_ne!(decoded, "parse-error", "trace text did not parse");
        parse_trace_output(&decoded, commands.len())
    }
}

pub fn run_cli_bin(
    cwd: &Path,
    argv: &[String],
    env_db: Option<&str>,
    clock: i64,
    uuid: &str,
) -> CliTraceOutput {
    let mut command = Command::new(env!("CARGO_BIN_EXE_flygraph-cli"));
    command
        .current_dir(cwd)
        .args(argv)
        .env("FLYGRAPH_TEST_CLOCK", clock.to_string())
        .env("FLYGRAPH_TEST_UUID", uuid)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    match env_db {
        Some(path) => {
            command.env("FLYGRAPH_DB", path);
        }
        None => {
            command.env_remove("FLYGRAPH_DB");
        }
    }
    let output = command.output().expect("run flygraph-cli");
    let exit_code = output.status.code().expect("cli exit code") as u8;
    CliTraceOutput {
        exit_code,
        stdout: String::from_utf8(output.stdout).expect("cli stdout utf-8"),
        stderr: String::from_utf8(output.stderr).expect("cli stderr utf-8"),
    }
}

fn remove_store_files(full: &Path) {
    let _ = fs::remove_file(full);
    let _ = fs::remove_file(sidecar(full, "-wal"));
    let _ = fs::remove_file(sidecar(full, "-shm"));
}

fn sidecar(full: &Path, suffix: &str) -> PathBuf {
    let mut path = full.as_os_str().to_os_string();
    path.push(suffix);
    PathBuf::from(path)
}

pub fn apply_setup_on_disk(root: &Path, setup: &StoreSetup) {
    match setup {
        StoreSetup::Missing(path) => {
            let full = resolve_under(root, path);
            remove_store_files(&full);
        }
        StoreSetup::Corrupt(path, msg) => {
            let full = resolve_under(root, path);
            if let Some(parent) = full.parent() {
                fs::create_dir_all(parent).expect("create corrupt parent");
            }
            remove_store_files(&full);
            fs::write(&full, msg.as_bytes()).expect("write corrupt store");
        }
        StoreSetup::Init(path, now) => {
            assert_eq!(
                *now, 0,
                "GraphStore::open initializes event_clock at 0, so disk Init requires now == 0"
            );
            let full = resolve_under(root, path);
            if let Some(parent) = full.parent() {
                fs::create_dir_all(parent).expect("create init parent");
            }
            remove_store_files(&full);
            GraphStore::open(&full).expect("init store on disk");
        }
    }
}

pub fn resolve_under(root: &Path, path: &str) -> PathBuf {
    let candidate = Path::new(path);
    if candidate.is_absolute() {
        candidate.to_path_buf()
    } else {
        root.join(candidate)
    }
}

fn encode_trace(setups: &[StoreSetup], commands: &[CliCommand]) -> String {
    let mut text = String::new();
    for setup in setups {
        text.push_str(&encode_setup(setup));
        text.push('\n');
    }
    for command in commands {
        text.push_str(&encode_command(command));
    }
    hex_encode(text.as_bytes())
}

fn encode_setup(setup: &StoreSetup) -> String {
    match setup {
        StoreSetup::Missing(path) => format!("STORE {} missing", hex_encode(path.as_bytes())),
        StoreSetup::Corrupt(path, msg) => format!(
            "STORE {} corrupt {}",
            hex_encode(path.as_bytes()),
            hex_encode(msg.as_bytes())
        ),
        StoreSetup::Init(path, now) => {
            format!("STORE {} init {now}", hex_encode(path.as_bytes()))
        }
    }
}

fn encode_command(command: &CliCommand) -> String {
    let db = match &command.env_db {
        Some(path) => hex_encode(path.as_bytes()),
        None => "-".to_string(),
    };
    let mut text = format!(
        "CMD\n{}\n{}\n{}\n{}\n",
        command.clock,
        hex_encode(command.uuid.as_bytes()),
        db,
        command.argv.len()
    );
    for arg in &command.argv {
        text.push_str(&hex_encode(arg.as_bytes()));
        text.push('\n');
    }
    text
}

fn hex_encode(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        out.push(HEX[(byte >> 4) as usize] as char);
        out.push(HEX[(byte & 0x0f) as usize] as char);
    }
    out
}

fn hex_decode(text: &str) -> Vec<u8> {
    let filtered: String = text
        .chars()
        .filter(|c| !matches!(c, ' ' | '\n' | '\r' | '\t'))
        .collect();
    assert!(
        filtered.len().is_multiple_of(2),
        "odd hex length: {filtered}"
    );
    let mut bytes = Vec::with_capacity(filtered.len() / 2);
    let chars: Vec<char> = filtered.chars().collect();
    let mut index = 0;
    while index < chars.len() {
        let hi = hex_nibble(chars[index]);
        let lo = hex_nibble(chars[index + 1]);
        bytes.push((hi << 4) | lo);
        index += 2;
    }
    bytes
}

fn hex_nibble(c: char) -> u8 {
    match c {
        '0'..='9' => c as u8 - b'0',
        'a'..='f' => c as u8 - b'a' + 10,
        'A'..='F' => c as u8 - b'A' + 10,
        _ => panic!("invalid hex digit {c}"),
    }
}

fn invoke_trace_bin(hex_stdin: &str) -> String {
    let bin = TRACE_BIN.get_or_init(compile_trace_bin);
    let mut child = spawn_trace(bin);
    let mut stdin = child.stdin.take().expect("trace stdin");
    let payload = hex_stdin.as_bytes().to_vec();
    let writer = std::thread::spawn(move || stdin.write_all(&payload));
    let output = child.wait_with_output().expect("trace binary ran");
    writer
        .join()
        .expect("writer thread")
        .expect("trace binary read stdin");
    let stdout = String::from_utf8(output.stdout).expect("trace stdout utf-8");
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(
        output.status.success(),
        "trace binary failed:\n{stdout}{stderr}"
    );
    String::from_utf8(hex_decode(stdout.trim())).expect("trace stdout hex utf-8")
}

fn spawn_trace(bin: &Path) -> std::process::Child {
    if bin.extension().and_then(|ext| ext.to_str()) == Some("sh") {
        Command::new("sh")
            .arg(bin)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .expect("lean --run wrapper")
    } else {
        Command::new(bin)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .expect("compiled Lean trace binary")
    }
}

fn compile_trace_bin() -> PathBuf {
    let dir = leak_temp_dir();
    let source = dir.join("trace.lean");
    let c_file = dir.join("trace.c");
    let bin = dir.join("trace");
    let wrapper = format!("{CORE}\n{CLI}\n{TRACE}");
    fs::write(&source, wrapper).expect("write Lean wrapper");
    let compiled = command_output(
        Command::new("lean")
            .arg("--root")
            .arg(&dir)
            .arg("-c")
            .arg(&c_file)
            .arg(&source),
        "lean -c",
    );
    assert_success(&compiled, "lean -c");
    if leanc_available() {
        let linked = command_output(
            Command::new("leanc")
                .arg("-O2")
                .arg("-o")
                .arg(&bin)
                .arg(&c_file),
            "leanc -O2",
        );
        assert_success(&linked, "leanc -O2");
        bin
    } else {
        write_run_wrapper(&dir, &source)
    }
}

fn leak_temp_dir() -> PathBuf {
    let dir = TempDir::new();
    let path = dir.path().to_path_buf();
    std::mem::forget(dir);
    path
}

fn leanc_available() -> bool {
    Command::new("leanc")
        .arg("--version")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|status| status.success())
        .unwrap_or(false)
}

fn write_run_wrapper(dir: &Path, source: &Path) -> PathBuf {
    let wrapper = dir.join("trace.sh");
    let script = format!(
        "#!/bin/sh\nexec lean --run \"{}\" \"$@\"\n",
        source.display()
    );
    fs::write(&wrapper, script).expect("write lean --run wrapper");
    wrapper
}

fn command_output(command: &mut Command, what: &str) -> std::process::Output {
    command
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .unwrap_or_else(|error| panic!("{what} failed to start: {error}"))
}

fn assert_success(output: &std::process::Output, what: &str) {
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "{what} failed:\n{stdout}{stderr}");
}

fn parse_trace_output(decoded: &str, expected: usize) -> Vec<CliTraceOutput> {
    parse_steps(decoded, expected)
        .unwrap_or_else(|| panic!("could not parse {expected} trace steps from {decoded:?}"))
}

fn parse_steps(decoded: &str, expected: usize) -> Option<Vec<CliTraceOutput>> {
    if expected == 0 {
        return decoded.is_empty().then(Vec::new);
    }
    parse_steps_from(decoded, expected)
}

fn parse_steps_from(rest: &str, remaining: usize) -> Option<Vec<CliTraceOutput>> {
    if remaining == 1 {
        return try_parse_step(rest).map(|step| vec![step]);
    }
    next_step_split(rest, remaining)
}

fn next_step_split(rest: &str, remaining: usize) -> Option<Vec<CliTraceOutput>> {
    let sep = "\n---\n";
    let mut search_from = 0;
    while let Some(rel) = rest[search_from..].find(sep) {
        let at = search_from + rel;
        if let Some(steps) = take_step_at(rest, at, sep.len(), remaining) {
            return Some(steps);
        }
        search_from = at + 1;
    }
    None
}

fn take_step_at(
    rest: &str,
    at: usize,
    sep_len: usize,
    remaining: usize,
) -> Option<Vec<CliTraceOutput>> {
    let step = try_parse_step(&rest[..at])?;
    let mut steps = vec![step];
    steps.extend(parse_steps_from(&rest[at + sep_len..], remaining - 1)?);
    Some(steps)
}

fn try_parse_step(block: &str) -> Option<CliTraceOutput> {
    let (code, rest) = block.split_once('\n')?;
    let exit_code: u8 = code.parse().ok()?;
    if !matches!(exit_code, 0 | 2 | 3 | 4 | 5 | 6) {
        return None;
    }
    let (stdout, stderr) = try_split_streams(exit_code, rest)?;
    Some(CliTraceOutput {
        exit_code,
        stdout,
        stderr,
    })
}

fn try_split_streams(exit_code: u8, rest: &str) -> Option<(String, String)> {
    if exit_code == 0 {
        let stdout = rest.strip_suffix('\n')?;
        Some((stdout.to_string(), String::new()))
    } else {
        let stderr = rest.strip_prefix('\n')?;
        Some((String::new(), stderr.to_string()))
    }
}

pub fn assert_well_formed(output: &CliTraceOutput) {
    assert!(
        matches!(output.exit_code, 0 | 2 | 3 | 4 | 5 | 6),
        "unexpected exit code {}",
        output.exit_code
    );
    if output.exit_code == 0 {
        assert!(
            output.stderr.is_empty(),
            "success wrote stderr: {:?}",
            output.stderr
        );
    } else {
        assert!(
            output.stdout.is_empty(),
            "error wrote stdout: {:?}",
            output.stdout
        );
    }
}
