use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use proptest::prelude::*;
use proptest::strategy::BoxedStrategy;

const UUID: &str = "00000000-0000-0000-0000-000000000001";
const HELP_TEXT: &str = "flygraph\ninit\nstore init|clock\nvocab list|add|retire\nnode record|retire|get|list|unclaimed|history\nedge record|retire|get|list\nclaim acquire|retire|transfer|list|get|history\nevent list\n--db --now --format --help --version";
const VERSION_TEXT: &str = "flygraph 0.1.0";
static TEMP_SEQ: AtomicU64 = AtomicU64::new(0);

struct TempDir(PathBuf);

impl TempDir {
    fn new() -> Self {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("clock")
            .as_nanos();
        let seq = TEMP_SEQ.fetch_add(1, Ordering::Relaxed);
        let dir = std::env::temp_dir().join(format!(
            "flygraph-cli-standalone-{}-{}-{}",
            std::process::id(),
            nanos,
            seq
        ));
        fs::create_dir_all(&dir).expect("create temp dir");
        TempDir(dir)
    }

    fn path(&self) -> &Path {
        &self.0
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

struct CliOut {
    exit_code: i32,
    stdout: String,
    stderr: String,
}

fn bin() -> &'static str {
    env!("CARGO_BIN_EXE_flygraph")
}

fn run_cli(
    cwd: &Path,
    argv: &[&str],
    env_db: Option<&str>,
    clock: Option<i64>,
    uuid: Option<&str>,
) -> CliOut {
    let mut command = Command::new(bin());
    command
        .current_dir(cwd)
        .args(argv)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .env_remove("FLYGRAPH_DB")
        .env_remove("FLYGRAPH_TEST_CLOCK")
        .env_remove("FLYGRAPH_TEST_UUID");
    if let Some(path) = env_db {
        command.env("FLYGRAPH_DB", path);
    }
    if let Some(now) = clock {
        command.env("FLYGRAPH_TEST_CLOCK", now.to_string());
    }
    if let Some(id) = uuid {
        command.env("FLYGRAPH_TEST_UUID", id);
    }
    let output = command.output().expect("run flygraph");
    CliOut {
        exit_code: output.status.code().expect("cli exit code"),
        stdout: String::from_utf8(output.stdout).expect("cli stdout utf-8"),
        stderr: String::from_utf8(output.stderr).expect("cli stderr utf-8"),
    }
}

fn run_ok(cwd: &Path, argv: &[&str]) -> CliOut {
    run_cli(cwd, argv, None, Some(1), Some(UUID))
}

fn json_path(path: &str) -> String {
    format!("{{\"path\":\"{path}\"}}")
}

fn json_i64_field(json: &str, key: &str) -> i64 {
    let needle = format!("\"{key}\":");
    let start = json.find(&needle).expect("json field") + needle.len();
    let rest = &json[start..];
    let end = rest.find([',', '}']).expect("json number end");
    rest[..end].parse().expect("json number")
}

fn json_string_field<'a>(json: &'a str, key: &str) -> &'a str {
    let needle = format!("\"{key}\":\"");
    let start = json.find(&needle).expect("json field") + needle.len();
    let rest = &json[start..];
    let end = rest.find('"').expect("json string end");
    &rest[..end]
}

fn assert_sidecars_inside(root: &Path) {
    assert!(!root.join("flygraph.db-wal").exists());
    assert!(!root.join("flygraph.db-shm").exists());
    let wal = root.join(".flygraph/flygraph.db-wal");
    let shm = root.join(".flygraph/flygraph.db-shm");
    if wal.exists() {
        assert!(wal.starts_with(root.join(".flygraph")));
    }
    if shm.exists() {
        assert!(shm.starts_with(root.join(".flygraph")));
    }
}

#[test]
fn default_path_creates_dot_flygraph_on_init_and_store_init() {
    let init_dir = TempDir::new();
    let init = run_ok(init_dir.path(), &["init"]);
    assert_eq!(init.exit_code, 0);
    assert_eq!(init.stdout, json_path(".flygraph/flygraph.db"));
    assert!(init_dir.path().join(".flygraph/flygraph.db").is_file());
    assert_sidecars_inside(init_dir.path());

    let store_dir = TempDir::new();
    let store = run_ok(store_dir.path(), &["store", "init"]);
    assert_eq!(store.exit_code, 0);
    assert_eq!(store.stdout, json_path(".flygraph/flygraph.db"));
    assert!(store_dir.path().join(".flygraph/flygraph.db").is_file());
    assert_sidecars_inside(store_dir.path());
}

#[test]
fn init_creates_missing_nested_parent_dirs() {
    let dir = TempDir::new();
    let nested = "nested/deep/graph.db";
    let init = run_ok(dir.path(), &["init", "--db", nested]);
    assert_eq!(init.exit_code, 0);
    assert_eq!(init.stdout, json_path(nested));
    assert!(dir.path().join(nested).is_file());

    let store_dir = TempDir::new();
    let store = run_ok(store_dir.path(), &["store", "init", "--db", nested]);
    assert_eq!(store.exit_code, 0);
    assert_eq!(store.stdout, json_path(nested));
    assert!(store_dir.path().join(nested).is_file());
}

fn assert_flag_beats_env() {
    let dir = TempDir::new();
    let flag = run_cli(
        dir.path(),
        &["init", "--db", "flag.db"],
        Some("env.db"),
        Some(1),
        Some(UUID),
    );
    assert_eq!(flag.exit_code, 0);
    assert_eq!(flag.stdout, json_path("flag.db"));
    assert!(dir.path().join("flag.db").is_file());
    assert!(!dir.path().join("env.db").exists());
    assert!(!dir.path().join(".flygraph/flygraph.db").exists());
}

fn assert_env_beats_default() {
    let env_dir = TempDir::new();
    let env = run_cli(
        env_dir.path(),
        &["store", "init"],
        Some("env.db"),
        Some(1),
        Some(UUID),
    );
    assert_eq!(env.exit_code, 0);
    assert_eq!(env.stdout, json_path("env.db"));
    assert!(env_dir.path().join("env.db").is_file());
    assert!(!env_dir.path().join(".flygraph").exists());
}

fn assert_default_path() {
    let default_dir = TempDir::new();
    let default = run_ok(default_dir.path(), &["init"]);
    assert_eq!(default.stdout, json_path(".flygraph/flygraph.db"));
    assert!(default_dir.path().join(".flygraph/flygraph.db").is_file());
}

#[test]
fn db_flag_beats_env_and_default_path() {
    assert_flag_beats_env();
    assert_env_beats_default();
    assert_default_path();
}

#[test]
fn missing_db_on_non_init_creates_no_stray_files() {
    let dir = TempDir::new();
    let missing = run_ok(dir.path(), &["store", "clock"]);
    assert_eq!(missing.exit_code, 3);
    assert_eq!(missing.stderr, "NOT_FOUND: database does not exist");
    assert!(missing.stdout.is_empty());
    assert!(!dir.path().join(".flygraph").exists());
    assert!(!dir.path().join(".flygraph/flygraph.db").exists());

    let nested = run_ok(dir.path(), &["vocab", "list", "--db", "no/such/graph.db"]);
    assert_eq!(nested.exit_code, 3);
    assert!(!dir.path().join("no").exists());
    assert!(!dir.path().join("no/such/graph.db").exists());
}

#[test]
fn corrupt_db_returns_storage_error() {
    let dir = TempDir::new();
    fs::write(dir.path().join("bad.db"), b"not-a-sqlite-database").expect("write corrupt");
    let out = run_ok(dir.path(), &["store", "clock", "--db", "bad.db"]);
    assert_eq!(out.exit_code, 6);
    assert!(out.stdout.is_empty());
    assert!(out.stderr.starts_with("STORAGE:"));
}

fn write_empty_db(path: &Path) {
    fs::write(path, b"").expect("write empty db");
}

fn assert_empty_db_unchanged(path: &Path) {
    let meta = fs::metadata(path).expect("empty db metadata");
    assert_eq!(meta.len(), 0);
    let wal = PathBuf::from(format!("{}-wal", path.display()));
    let shm = PathBuf::from(format!("{}-shm", path.display()));
    assert!(!wal.exists());
    assert!(!shm.exists());
}

fn assert_empty_db_storage_error(out: &CliOut, path: &Path) {
    assert_eq!(out.exit_code, 6);
    assert!(out.stdout.is_empty());
    assert_eq!(out.stderr, "STORAGE: database file is empty");
    assert_empty_db_unchanged(path);
}

#[test]
fn empty_db_file_on_read_commands_is_storage_error_and_unchanged() {
    let dir = TempDir::new();
    let path = dir.path().join("empty.db");
    write_empty_db(&path);
    let clock = run_ok(dir.path(), &["store", "clock", "--db", "empty.db"]);
    assert_empty_db_storage_error(&clock, &path);
    let listed = run_ok(dir.path(), &["node", "list", "--db", "empty.db"]);
    assert_empty_db_storage_error(&listed, &path);
}

#[test]
fn empty_db_file_on_non_init_writes_is_storage_error_and_unchanged() {
    let dir = TempDir::new();
    let path = dir.path().join("empty.db");
    write_empty_db(&path);
    let vocab = run_ok(dir.path(), &["vocab", "add", "k", "--db", "empty.db"]);
    assert_empty_db_storage_error(&vocab, &path);
    let record = run_ok(
        dir.path(),
        &["node", "record", "n1", "k", "--db", "empty.db"],
    );
    assert_empty_db_storage_error(&record, &path);
}

#[test]
fn init_and_store_init_accept_existing_empty_file() {
    let init_dir = TempDir::new();
    let init_path = init_dir.path().join("a.db");
    write_empty_db(&init_path);
    let init = run_ok(init_dir.path(), &["init", "--db", "a.db"]);
    assert_eq!(init.exit_code, 0);
    let init_clock = run_ok(init_dir.path(), &["store", "clock", "--db", "a.db"]);
    assert_eq!(init_clock.exit_code, 0);

    let store_dir = TempDir::new();
    let store_path = store_dir.path().join("b.db");
    write_empty_db(&store_path);
    let store = run_ok(store_dir.path(), &["store", "init", "--db", "b.db"]);
    assert_eq!(store.exit_code, 0);
    let store_clock = run_ok(store_dir.path(), &["store", "clock", "--db", "b.db"]);
    assert_eq!(store_clock.exit_code, 0);
}

#[test]
fn empty_db_file_via_env_and_default_path() {
    let env_dir = TempDir::new();
    let env_path = env_dir.path().join("empty.db");
    write_empty_db(&env_path);
    let env = run_cli(
        env_dir.path(),
        &["store", "clock"],
        Some("empty.db"),
        Some(1),
        Some(UUID),
    );
    assert_eq!(env.exit_code, 6);
    assert_empty_db_unchanged(&env_path);

    let default_dir = TempDir::new();
    fs::create_dir_all(default_dir.path().join(".flygraph")).expect("create .flygraph");
    let default_path = default_dir.path().join(".flygraph/flygraph.db");
    write_empty_db(&default_path);
    let default = run_ok(default_dir.path(), &["store", "clock"]);
    assert_eq!(default.exit_code, 6);
    assert_empty_db_unchanged(&default_path);
}

fn unix_now() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .expect("clock")
        .as_secs() as i64
}

fn seed_unhooked_store(dir: &Path) {
    assert_eq!(run_cli(dir, &["init"], None, None, None).exit_code, 0);
    assert_eq!(
        run_cli(dir, &["vocab", "add", "node"], None, None, None).exit_code,
        0
    );
    assert_eq!(
        run_cli(dir, &["node", "record", "n1", "node"], None, None, None).exit_code,
        0
    );
}

fn assert_wall_clock(dir: &Path, before: i64) {
    let clock = run_cli(dir, &["store", "clock"], None, None, None);
    assert_eq!(clock.exit_code, 0);
    let stamped = json_i64_field(&clock.stdout, "last_recorded_at");
    let after = unix_now();
    assert!(stamped >= before);
    assert!(stamped <= after);
}

fn assert_random_v4_claim(dir: &Path) {
    let acquire = run_cli(
        dir,
        &["claim", "acquire", "n1", "alice", "--ttl", "30"],
        None,
        None,
        None,
    );
    assert_eq!(acquire.exit_code, 0);
    let got = run_cli(dir, &["claim", "get", "n1"], None, None, None);
    assert_eq!(got.exit_code, 0);
    let claim_id = json_string_field(&got.stdout, "claim_id");
    assert_canonical_v4(claim_id);
}

fn assert_canonical_v4(claim_id: &str) {
    assert_eq!(claim_id.len(), 36);
    assert_eq!(claim_id.chars().filter(|c| *c == '-').count(), 4);
    assert!(claim_id.chars().all(|c| c.is_ascii_hexdigit() || c == '-'));
    assert_eq!(claim_id, claim_id.to_ascii_lowercase());
    let version = claim_id.chars().nth(14).expect("version nibble");
    assert_eq!(version, '4');
}

#[test]
fn default_clock_and_uuid_when_test_hooks_unset() {
    let dir = TempDir::new();
    let before = unix_now();
    seed_unhooked_store(dir.path());
    assert_wall_clock(dir.path(), before);
    assert_random_v4_claim(dir.path());
}

#[test]
fn help_and_version_match_expected_text() {
    let dir = TempDir::new();
    let help = run_cli(dir.path(), &["--help"], None, None, None);
    assert_eq!(help.exit_code, 0);
    assert_eq!(help.stdout, HELP_TEXT);
    assert!(help.stderr.is_empty());
    let version = run_cli(dir.path(), &["--version"], None, None, None);
    assert_eq!(version.exit_code, 0);
    assert_eq!(version.stdout, VERSION_TEXT);
    assert!(version.stderr.is_empty());
}

fn argv_token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(String::new()),
        Just("--help".to_string()),
        Just("--version".to_string()),
        Just("init".to_string()),
        Just("store".to_string()),
        Just("clock".to_string()),
        Just("vocab".to_string()),
        Just("list".to_string()),
        Just("add".to_string()),
        Just("node".to_string()),
        Just("record".to_string()),
        Just("--db".to_string()),
        Just("--now".to_string()),
        Just("--format".to_string()),
        Just("graph.db".to_string()),
        "[a-zA-Z0-9_.:-]{0,12}",
    ]
}

fn structured_round_trip_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        Just(vec!["store".to_string(), "clock".to_string()]),
        Just(vec!["vocab".to_string(), "list".to_string()]),
        Just(vec![
            "vocab".to_string(),
            "add".to_string(),
            "node".to_string()
        ]),
        Just(vec![
            "node".to_string(),
            "record".to_string(),
            "n1".to_string(),
            "node".to_string()
        ]),
        Just(vec!["node".to_string(), "list".to_string()]),
        Just(vec![
            "node".to_string(),
            "get".to_string(),
            "n1".to_string()
        ]),
        Just(vec!["event".to_string(), "list".to_string()]),
    ]
    .boxed()
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 32,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn binary_round_trip_against_sqlite(
        commands in proptest::collection::vec(structured_round_trip_argv(), 1..8),
    ) {
        let dir = TempDir::new();
        let init = run_ok(dir.path(), &["init", "--db", "graph.db"]);
        prop_assert_eq!(init.exit_code, 0);
        for argv in &commands {
            let args: Vec<&str> = argv.iter().map(String::as_str).collect();
            let mut with_db = args.clone();
            with_db.push("--db");
            with_db.push("graph.db");
            let out = run_ok(dir.path(), &with_db);
            prop_assert!(matches!(out.exit_code, 0 | 2 | 3 | 4 | 5 | 6));
            if out.exit_code == 0 {
                prop_assert!(out.stderr.is_empty());
            } else {
                prop_assert!(out.stdout.is_empty());
            }
        }
        let listed = run_ok(dir.path(), &["node", "list", "--db", "graph.db"]);
        prop_assert_eq!(listed.exit_code, 0);
        let clock = run_ok(dir.path(), &["store", "clock", "--db", "graph.db"]);
        prop_assert_eq!(clock.exit_code, 0);
        prop_assert!(dir.path().join("graph.db").is_file());
    }

    #[test]
    fn adversarial_argv_never_panics(
        argv in proptest::collection::vec(argv_token(), 0..8),
    ) {
        let dir = TempDir::new();
        let args: Vec<&str> = argv.iter().map(String::as_str).collect();
        let out = run_cli(dir.path(), &args, None, Some(1), Some(UUID));
        prop_assert!(matches!(out.exit_code, 0 | 2 | 3 | 4 | 5 | 6));
        if out.exit_code == 0 {
            prop_assert!(out.stderr.is_empty());
        } else {
            prop_assert!(out.stdout.is_empty());
        }
    }
}
