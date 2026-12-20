use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use proptest::prelude::*;
use proptest::strategy::BoxedStrategy;

const UUID: &str = "00000000-0000-0000-0000-000000000001";
const HELP_TEXT: &str = "flygraph\ninit\nready\nstore init\nstore clock\nvocab list\nvocab add <kind>\nvocab retire <kind>\nnode record <node_id> <kind>\nnode retire <node_id>\nnode get <node_id>\nnode list\nnode unclaimed\nnode ready\nnode history <node_id>\nedge record <edge_id> <src_node_id> <dst_node_id> <kind>\nedge retire <edge_id> <src_node_id> <dst_node_id>\nedge get <edge_id>\nedge list\nclaim acquire <node_id> <holder>\nclaim retire <claim_id>\nclaim transfer <claim_id> <holder>\nclaim list\nclaim get <node_id>\nclaim history <node_id>\nevent list\n--db <path> default .flygraph/flygraph.db\n--now <i64>\n--format text|json default json\n--help\n-h\n--version\n-V\nhelp\n0 ok\n2 usage\n3 not found\n4 conflict\n5 invariant\n6 storage\n";
const VERSION_TEXT: &str = "flygraph 0.2.0";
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
    format!("{{\"path\":\"{path}\"}}\n")
}

fn json_error(code: &str, exit_code: i32, message: &str) -> String {
    format!("{{\"code\":\"{code}\",\"exit_code\":{exit_code},\"message\":\"{message}\"}}\n")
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
    assert_eq!(
        missing.stderr,
        json_error("NOT_FOUND", 3, "database does not exist")
    );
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
    assert!(out.stderr.contains("\"code\":\"STORAGE\""));
    assert!(out.stderr.ends_with('\n'));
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
    assert_eq!(
        out.stderr,
        json_error("STORAGE", 6, "database file is empty")
    );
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

fn sidecar(path: &Path, suffix: &str) -> PathBuf {
    PathBuf::from(format!("{}{suffix}", path.display()))
}

fn assert_no_sidecars(path: &Path) {
    assert!(!sidecar(path, "-wal").exists());
    assert!(!sidecar(path, "-shm").exists());
}

fn assert_storage_text(out: &CliOut, message: &str) {
    assert_eq!(out.exit_code, 6);
    assert!(out.stdout.is_empty());
    assert_eq!(out.stderr, format!("{message}\n"));
}

#[test]
fn directory_db_path_keeps_storage_error_and_creates_no_sidecars() {
    let dir = TempDir::new();
    fs::create_dir_all(dir.path().join("adir")).expect("directory db");
    let text = run_ok(
        dir.path(),
        &["store", "clock", "--db", "adir", "--format", "text"],
    );
    assert_storage_text(&text, "STORAGE: unable to open database file: adir");
    let json = run_ok(dir.path(), &["store", "clock", "--db", "adir"]);
    assert_eq!(json.exit_code, 6);
    assert_eq!(
        json.stderr,
        json_error("STORAGE", 6, "unable to open database file: adir")
    );
    assert_no_sidecars(&dir.path().join("adir"));
    assert!(dir.path().join("adir").is_dir());
}

#[test]
fn truncated_and_corrupt_db_files_are_storage_errors_without_sidecars() {
    let dir = TempDir::new();
    let trunc = dir.path().join("trunc.db");
    fs::write(&trunc, b"SQLite").expect("truncated");
    let trunc_out = run_ok(
        dir.path(),
        &["store", "clock", "--db", "trunc.db", "--format", "text"],
    );
    assert_storage_text(&trunc_out, "STORAGE: database file is truncated: 6 bytes");
    assert_eq!(fs::read(&trunc).expect("trunc bytes"), b"SQLite");
    assert_no_sidecars(&trunc);

    let junk = dir.path().join("junk.db");
    fs::write(&junk, vec![b'x'; 221]).expect("junk");
    let junk_out = run_ok(
        dir.path(),
        &["store", "clock", "--db", "junk.db", "--format", "text"],
    );
    assert_storage_text(&junk_out, "STORAGE: file is not a database");
    assert_eq!(fs::metadata(&junk).expect("junk meta").len(), 221);
    assert_no_sidecars(&junk);
}

fn make_readonly(path: &Path) {
    let mut perm = fs::metadata(path).expect("meta").permissions();
    perm.set_readonly(true);
    fs::set_permissions(path, perm).expect("readonly");
}

fn write_open_fails(path: &Path) -> bool {
    fs::OpenOptions::new().write(true).open(path).is_err()
}

#[test]
fn unwritable_db_file_is_storage_error_and_creates_no_sidecars() {
    let dir = TempDir::new();
    let path = dir.path().join("ro.db");
    assert_eq!(run_ok(dir.path(), &["init", "--db", "ro.db"]).exit_code, 0);
    make_readonly(&path);
    if !write_open_fails(&path) {
        return;
    }
    let before = fs::read(&path).expect("bytes");
    let out = run_ok(
        dir.path(),
        &["store", "clock", "--db", "ro.db", "--format", "text"],
    );
    assert_eq!(out.exit_code, 6);
    assert!(out.stdout.is_empty());
    assert!(out.stderr.starts_with("STORAGE:"));
    assert!(out.stderr.ends_with('\n'));
    assert_eq!(fs::read(&path).expect("bytes"), before);
    assert_no_sidecars(&path);
}

fn seed_retire_store(dir: &Path) {
    assert_eq!(run_ok(dir, &["init", "--db", "graph.db"]).exit_code, 0);
    assert_eq!(
        run_ok(dir, &["vocab", "add", "node", "--db", "graph.db"]).exit_code,
        0
    );
    assert_eq!(
        run_ok(dir, &["node", "record", "n1", "node", "--db", "graph.db"]).exit_code,
        0
    );
    assert_eq!(
        run_ok(dir, &["node", "record", "n2", "node", "--db", "graph.db"]).exit_code,
        0
    );
    assert_eq!(
        run_ok(
            dir,
            &[
                "edge", "record", "e1", "n1", "n2", "node", "--db", "graph.db"
            ]
        )
        .exit_code,
        0
    );
}

fn assert_edge_retired(dir: &Path) {
    let edge = run_ok(
        dir,
        &[
            "edge", "retire", "e1", "n1", "n2", "--db", "graph.db", "--format", "text",
        ],
    );
    assert_eq!(edge.exit_code, 0);
    assert_eq!(edge.stdout, "6\n");
    let edge_got = run_ok(
        dir,
        &["edge", "get", "e1", "--db", "graph.db", "--format", "text"],
    );
    assert_eq!(edge_got.exit_code, 0);
    assert!(edge_got.stdout.is_empty());
}

fn assert_node_retired(dir: &Path) {
    let node = run_ok(
        dir,
        &[
            "node", "retire", "n2", "--db", "graph.db", "--format", "text",
        ],
    );
    assert_eq!(node.exit_code, 0);
    assert_eq!(node.stdout, "7\n");
    let got = run_ok(
        dir,
        &["node", "get", "n2", "--db", "graph.db", "--format", "text"],
    );
    assert_eq!(got.exit_code, 0);
    assert!(got.stdout.is_empty());
    let history = run_ok(
        dir,
        &[
            "node", "history", "n2", "--db", "graph.db", "--format", "text",
        ],
    );
    assert_eq!(history.stdout, "1 7 n2 flygraph:retired -\n1 4 n2 node -\n");
    let listed = run_ok(
        dir,
        &["node", "list", "--db", "graph.db", "--format", "text"],
    );
    assert!(listed.stdout.contains("n1"));
    assert!(!listed.stdout.contains("n2"));
}

fn assert_retired_events_and_vocab(dir: &Path) {
    let events = run_ok(
        dir,
        &["event", "list", "--db", "graph.db", "--format", "text"],
    );
    assert!(events.stdout.contains("edge 6 e1 n1 n2 flygraph:retired"));
    assert!(events.stdout.contains("node 7 n2 flygraph:retired -"));
    let vocab = run_ok(
        dir,
        &["vocab", "list", "--db", "graph.db", "--format", "text"],
    );
    assert!(vocab.stdout.contains("flygraph:lease"));
    assert!(vocab.stdout.contains("flygraph:retired"));
}

#[test]
fn node_and_edge_retire_match_retired_kind_rows() {
    let dir = TempDir::new();
    seed_retire_store(dir.path());
    assert_edge_retired(dir.path());
    assert_node_retired(dir.path());
    assert_retired_events_and_vocab(dir.path());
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
    assert_eq!(version.stdout, format!("{VERSION_TEXT}\n"));
    assert!(version.stderr.is_empty());
}

fn argv_token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(String::new()),
        Just("--help".to_string()),
        Just("--version".to_string()),
        Just("init".to_string()),
        Just("ready".to_string()),
        Just("--view".to_string()),
        Just("--depends-on".to_string()),
        Just("--done-kind".to_string()),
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
        Just(vec!["node".to_string(), "ready".to_string()]),
        Just(vec!["ready".to_string()]),
        Just(vec![
            "node".to_string(),
            "get".to_string(),
            "n1".to_string(),
            "--view".to_string(),
            "nodes".to_string()
        ]),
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

const STORE_INIT_HELP: &str = "store init\n--db <path> default .flygraph/flygraph.db\n--now <i64>\n--format text|json default json\n--help\n-h\n--version\n-V\nhelp\n0 ok\n2 usage\n3 not found\n4 conflict\n5 invariant\n6 storage\n";
const NODE_HELP: &str = "node\nrecord <node_id> <kind>\nretire <node_id>\nget <node_id>\nlist\nunclaimed\nready\nhistory <node_id>\n";
const NODE_READY_HELP: &str = "node ready\n--depends-on <edge_kind>\n--done-kind <kind>\n--all-of <kind>\n--none-of <kind>\n--limit <nat> default 4294967295\n--view rows|nodes default rows\n--db <path> default .flygraph/flygraph.db\n--now <i64>\n--format text|json default json\n--help\n-h\n--version\n-V\nhelp\n0 ok\n2 usage\n3 not found\n4 conflict\n5 invariant\n6 storage\n";
const NODE_RECORD_HELP: &str = "node record <node_id> <kind>\n--value <string>\n--db <path> default .flygraph/flygraph.db\n--now <i64>\n--format text|json default json\n--help\n-h\n--version\n-V\nhelp\n0 ok\n2 usage\n3 not found\n4 conflict\n5 invariant\n6 storage\n";
const CLAIM_ACQUIRE_HELP: &str = "claim acquire <node_id> <holder>\n--ttl <i64>\n--expires-at <i64>\n--claim-id <uuid>\nexactly one of --ttl <i64> or --expires-at <i64> is required\n--db <path> default .flygraph/flygraph.db\n--now <i64>\n--format text|json default json\n--help\n-h\n--version\n-V\nhelp\n0 ok\n2 usage\n3 not found\n4 conflict\n5 invariant\n6 storage\n";

fn assert_root_help(dir: &Path) {
    let root = run_cli(dir, &["--help"], None, None, None);
    assert_eq!(root.exit_code, 0);
    assert_eq!(root.stdout, HELP_TEXT);
    assert!(root.stderr.is_empty());
    assert!(
        root.stdout
            .contains("--db <path> default .flygraph/flygraph.db")
    );
    assert!(root.stdout.contains("--format text|json default json"));
    assert!(root.stdout.contains("0 ok"));
    assert!(root.stdout.contains("6 storage"));
}

fn assert_space_help(dir: &Path) {
    for space in ["store", "vocab", "node", "edge", "claim", "event"] {
        let out = run_cli(dir, &[space, "--help"], None, None, None);
        assert_eq!(out.exit_code, 0, "{space} --help");
        assert!(out.stdout.starts_with(&format!("{space}\n")));
        assert!(out.stderr.is_empty());
    }
    let node = run_cli(dir, &["node", "--help"], None, None, None);
    assert_eq!(node.stdout, NODE_HELP);
}

fn assert_ready_help(dir: &Path) {
    let ready_help = run_cli(dir, &["ready", "--help"], None, None, None);
    let node_ready_help = run_cli(dir, &["node", "ready", "--help"], None, None, None);
    let help_ready = run_cli(dir, &["help", "ready"], None, None, None);
    assert_eq!(ready_help.exit_code, 0);
    assert_eq!(ready_help.stdout, NODE_READY_HELP);
    assert_eq!(ready_help.stdout, node_ready_help.stdout);
    assert_eq!(ready_help.stdout, help_ready.stdout);
}

fn assert_leaf_and_init_help(dir: &Path) {
    let leaf = run_cli(dir, &["node", "record", "--help"], None, None, None);
    assert_eq!(leaf.exit_code, 0);
    assert_eq!(leaf.stdout, NODE_RECORD_HELP);
    let init_help = run_cli(dir, &["init", "--help"], None, None, None);
    let store_init_help = run_cli(dir, &["store", "init", "--help"], None, None, None);
    assert_eq!(init_help.exit_code, 0);
    assert_eq!(init_help.stdout, STORE_INIT_HELP);
    assert_eq!(init_help.stdout, store_init_help.stdout);
    assert_ready_help(dir);
    let acquire = run_cli(dir, &["claim", "acquire", "--help"], None, None, None);
    let transfer = run_cli(dir, &["claim", "transfer", "--help"], None, None, None);
    assert_eq!(acquire.exit_code, 0);
    assert_eq!(acquire.stdout, CLAIM_ACQUIRE_HELP);
    assert!(
        transfer
            .stdout
            .contains("exactly one of --ttl <i64> or --expires-at <i64> is required")
    );
}

fn assert_unknown_help(dir: &Path) {
    let unknown = run_cli(dir, &["nope", "--help"], None, None, None);
    assert_eq!(unknown.exit_code, 2);
    assert!(unknown.stdout.is_empty());
    assert_eq!(
        unknown.stderr,
        json_error("USAGE", 2, "unknown command: nope")
    );
}

#[test]
fn scoped_help_covers_root_space_leaf_init_and_unknown() {
    let dir = TempDir::new();
    assert_root_help(dir.path());
    assert_space_help(dir.path());
    assert_leaf_and_init_help(dir.path());
    assert_unknown_help(dir.path());
}

fn seed_claim_node(dir: &Path) {
    assert_eq!(run_ok(dir, &["init"]).exit_code, 0);
    assert_eq!(run_ok(dir, &["vocab", "add", "node"]).exit_code, 0);
    assert_eq!(run_ok(dir, &["node", "record", "n1", "node"]).exit_code, 0);
}

fn assert_acquire_claim_id(dir: &Path) {
    let acquire = run_ok(
        dir,
        &[
            "claim",
            "acquire",
            "n1",
            "alice",
            "--ttl",
            "30",
            "--claim-id",
            UUID,
        ],
    );
    assert_eq!(acquire.exit_code, 0);
    assert_eq!(
        acquire.stdout,
        format!("{{\"event_id\":4,\"claim_id\":\"{UUID}\"}}\n")
    );
}

fn assert_transfer_claim_ids(dir: &Path) {
    let transfer = run_ok(
        dir,
        &[
            "claim",
            "transfer",
            UUID,
            "carol",
            "--ttl",
            "30",
            "--claim-id",
            "00000000-0000-0000-0000-000000000003",
        ],
    );
    assert_eq!(transfer.exit_code, 0);
    assert_eq!(
        transfer.stdout,
        "{\"event_id\":5,\"claim_id\":\"00000000-0000-0000-0000-000000000003\"}\n"
    );
    let transfer_text = run_ok(
        dir,
        &[
            "claim",
            "transfer",
            "00000000-0000-0000-0000-000000000003",
            "dave",
            "--ttl",
            "30",
            "--claim-id",
            "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
            "--format",
            "text",
        ],
    );
    assert_eq!(transfer_text.exit_code, 0);
    assert_eq!(
        transfer_text.stdout,
        "6 aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee\n"
    );
}

#[test]
fn claim_acquire_and_transfer_print_claim_id() {
    let dir = TempDir::new();
    seed_claim_node(dir.path());
    assert_acquire_claim_id(dir.path());
    assert_transfer_claim_ids(dir.path());
}

fn assert_parse_errors(dir: &Path) {
    let parse = run_ok(dir, &["--bogus"]);
    assert_eq!(parse.exit_code, 2);
    assert!(parse.stdout.is_empty());
    assert_eq!(
        parse.stderr,
        json_error("USAGE", 2, "unknown flag: --bogus")
    );
    let parse_text = run_ok(dir, &["--bogus", "--format", "text"]);
    assert_eq!(parse_text.exit_code, 2);
    assert_eq!(parse_text.stderr, "USAGE: unknown flag: --bogus\n");
}

fn assert_missing_errors(dir: &Path) {
    let missing = run_ok(dir, &["store", "clock"]);
    assert_eq!(missing.exit_code, 3);
    assert_eq!(
        missing.stderr,
        json_error("NOT_FOUND", 3, "database does not exist")
    );
    let missing_text = run_ok(dir, &["store", "clock", "--format", "text"]);
    assert_eq!(missing_text.stderr, "NOT_FOUND: database does not exist\n");
}

fn assert_empty_db_errors(dir: &Path) {
    fs::write(dir.join("empty.db"), b"").expect("write empty");
    let empty = run_ok(dir, &["store", "clock", "--db", "empty.db"]);
    assert_eq!(empty.exit_code, 6);
    assert!(empty.stdout.is_empty());
    assert_eq!(
        empty.stderr,
        json_error("STORAGE", 6, "database file is empty")
    );
    let empty_text = run_ok(
        dir,
        &["store", "clock", "--db", "empty.db", "--format", "text"],
    );
    assert_eq!(empty_text.stderr, "STORAGE: database file is empty\n");
}

#[test]
fn json_and_text_errors_cover_parse_missing_and_empty_db() {
    let dir = TempDir::new();
    assert_parse_errors(dir.path());
    assert_missing_errors(dir.path());
    assert_empty_db_errors(dir.path());
}

#[test]
fn nonempty_streams_end_with_newline_and_errors_keep_stdout_empty() {
    let dir = TempDir::new();
    let help = run_ok(dir.path(), &["--help"]);
    assert!(help.stdout.ends_with('\n'));
    assert!(help.stderr.is_empty());
    let version = run_ok(dir.path(), &["--version"]);
    assert_eq!(version.stdout, "flygraph 0.2.0\n");
    let init = run_ok(dir.path(), &["init"]);
    assert!(init.stdout.ends_with('\n'));
    let err = run_ok(dir.path(), &["store", "clock", "--db", "missing.db"]);
    assert!(err.stdout.is_empty());
    assert!(err.stderr.ends_with('\n'));
    let listed = run_ok(dir.path(), &["node", "list"]);
    assert_eq!(listed.exit_code, 0);
    assert_eq!(listed.stdout, "[]\n");
}

#[test]
fn usage_messages_name_the_flag_argument_or_constraint() {
    let dir = TempDir::new();
    let unknown = run_ok(dir.path(), &["--bogus"]);
    assert_eq!(
        unknown.stderr,
        json_error("USAGE", 2, "unknown flag: --bogus")
    );
    let dup = run_ok(
        dir.path(),
        &["vocab", "list", "--db", "a.db", "--db", "b.db"],
    );
    assert_eq!(dup.stderr, json_error("USAGE", 2, "duplicate flag: --db"));
    let expiry = run_ok(dir.path(), &["claim", "acquire", "n1", "agent-1"]);
    assert_eq!(
        expiry.stderr,
        json_error("USAGE", 2, "missing required flag: --ttl or --expires-at")
    );
    let both = run_ok(
        dir.path(),
        &[
            "claim",
            "acquire",
            "n1",
            "agent-1",
            "--ttl",
            "1",
            "--expires-at",
            "2",
        ],
    );
    assert_eq!(
        both.stderr,
        json_error("USAGE", 2, "conflicting flags: --ttl and --expires-at")
    );
}

fn assert_equals_and_leading_flags(dir: &Path) {
    let eq = run_ok(dir, &["store", "clock", "--format=json"]);
    let spaced = run_ok(dir, &["store", "clock", "--format", "json"]);
    assert_eq!(eq.exit_code, 0);
    assert_eq!(eq.stdout, spaced.stdout);
    let leading = run_ok(dir, &["--db", ".flygraph/flygraph.db", "store", "clock"]);
    assert_eq!(leading.exit_code, 0);
}

fn assert_value_keeps_equals_token(dir: &Path) {
    assert_eq!(run_ok(dir, &["vocab", "add", "node"]).exit_code, 0);
    let kept = run_ok(dir, &["node", "record", "n1", "node", "--value", "--a=b"]);
    assert_eq!(kept.exit_code, 0);
    let got = run_ok(dir, &["node", "get", "n1", "--format", "text"]);
    assert!(got.stdout.contains("--a=b"));
}

fn assert_short_help_version_and_help_command(dir: &Path) {
    let short_help = run_ok(dir, &["-h"]);
    assert_eq!(short_help.stdout, HELP_TEXT);
    let short_ver = run_ok(dir, &["-V"]);
    assert_eq!(short_ver.stdout, format!("{VERSION_TEXT}\n"));
    let help_cmd = run_ok(dir, &["help", "store", "clock"]);
    assert_eq!(help_cmd.exit_code, 0);
    assert!(help_cmd.stdout.starts_with("store clock\n"));
    let help_flags = run_ok(dir, &["node", "list", "--format", "text", "--help"]);
    assert_eq!(help_flags.exit_code, 0);
    assert!(help_flags.stdout.starts_with("node list\n"));
    let dup = run_ok(dir, &["--db", "a", "store", "clock", "--db", "b"]);
    assert_eq!(dup.stderr, json_error("USAGE", 2, "duplicate flag: --db"));
}

#[test]
fn flag_equals_pre_subcommand_globals_short_help_and_help_command() {
    let dir = TempDir::new();
    assert_eq!(run_ok(dir.path(), &["init"]).exit_code, 0);
    assert_equals_and_leading_flags(dir.path());
    assert_value_keeps_equals_token(dir.path());
    assert_short_help_version_and_help_command(dir.path());
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 16,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn flag_equals_matches_spaced_global_flags(
        path in "[a-z]{1,6}\\.db",
    ) {
        let dir = TempDir::new();
        let init_eq = run_ok(dir.path(), &["init", &format!("--db={path}")]);
        let init_sp = run_ok(dir.path(), &["init", "--db", &path]);
        prop_assert_eq!(init_eq.exit_code, 0);
        prop_assert_eq!(init_eq.stdout, init_sp.stdout);
        let clock_eq = run_ok(dir.path(), &[&format!("--db={path}"), "store", "clock"]);
        let clock_sp = run_ok(dir.path(), &["store", "clock", "--db", &path]);
        prop_assert_eq!(clock_eq.stdout, clock_sp.stdout);
    }
}

fn seed_ready_workflow(dir: &Path) {
    assert_eq!(run_ok(dir, &["init"]).exit_code, 0);
    assert_eq!(run_ok(dir, &["vocab", "add", "check"]).exit_code, 0);
    assert_eq!(run_ok(dir, &["vocab", "add", "pass"]).exit_code, 0);
    assert_eq!(run_ok(dir, &["vocab", "add", "depends"]).exit_code, 0);
    assert_eq!(
        run_ok(dir, &["node", "record", "step-1", "check"]).exit_code,
        0
    );
    assert_eq!(
        run_ok(dir, &["node", "record", "step-2", "check"]).exit_code,
        0
    );
    assert_eq!(
        run_ok(
            dir,
            &["edge", "record", "e1", "step-2", "step-1", "depends"]
        )
        .exit_code,
        0
    );
}

#[test]
fn ready_alias_and_view_cover_workflow_and_usage() {
    let dir = TempDir::new();
    seed_ready_workflow(dir.path());
    assert_ready_alias_filters(dir.path());
    assert_view_output_and_usage(dir.path());
}

fn assert_ready_alias_filters(dir: &Path) {
    let ready = run_ok(
        dir,
        &[
            "ready",
            "--depends-on",
            "depends",
            "--done-kind",
            "pass",
            "--all-of",
            "check",
        ],
    );
    let node_ready = run_ok(
        dir,
        &[
            "node",
            "ready",
            "--depends-on",
            "depends",
            "--done-kind",
            "pass",
            "--all-of",
            "check",
        ],
    );
    assert_eq!(ready.exit_code, 0);
    assert_eq!(ready.stdout, node_ready.stdout);
    assert!(ready.stdout.contains("step-1"));
    assert!(!ready.stdout.contains("step-2"));
    assert_eq!(
        run_ok(dir, &["node", "record", "step-1", "pass"]).exit_code,
        0
    );
    let after = run_ok(
        dir,
        &[
            "node",
            "ready",
            "--depends-on",
            "depends",
            "--done-kind",
            "pass",
            "--all-of",
            "check",
            "--none-of",
            "pass",
        ],
    );
    assert_eq!(after.exit_code, 0);
    assert!(after.stdout.contains("step-2"));
}

fn assert_view_output_and_usage(dir: &Path) {
    let grouped = run_ok(dir, &["node", "get", "step-1", "--view", "nodes"]);
    assert_eq!(grouped.exit_code, 0);
    assert!(grouped.stdout.contains("\"kinds\":["));
    assert!(grouped.stdout.contains("\"node_id\":\"step-1\""));
    let bad_view = run_ok(dir, &["node", "list", "--view", "tree"]);
    assert_eq!(bad_view.exit_code, 2);
    assert_eq!(
        bad_view.stderr,
        json_error("USAGE", 2, "invalid value for flag: --view")
    );
    let history_view = run_ok(dir, &["node", "history", "step-1", "--view", "nodes"]);
    assert_eq!(history_view.exit_code, 2);
    assert_eq!(
        history_view.stderr,
        json_error("USAGE", 2, "flag not allowed: --view")
    );
    let text = run_ok(
        dir,
        &["node", "list", "--view", "nodes", "--format", "text"],
    );
    let rows = run_ok(dir, &["node", "list", "--format", "text"]);
    assert_eq!(text.stdout, rows.stdout);
}
