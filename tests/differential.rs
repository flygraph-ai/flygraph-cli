mod common;

use common::{
    CliCommand, CliTraceClient, CliTraceOutput, StoreSetup, TempDir, apply_setup_on_disk,
    assert_well_formed, run_cli_bin,
};
use proptest::prelude::*;

const UUID: &str = "00000000-0000-0000-0000-000000000001";

fn cmd(clock: i64, env_db: Option<&str>, argv: &[&str]) -> CliCommand {
    CliCommand {
        clock,
        uuid: UUID.to_string(),
        env_db: env_db.map(str::to_string),
        argv: argv.iter().map(|arg| (*arg).to_string()).collect(),
    }
}

fn run_ok(setups: &[StoreSetup], commands: &[CliCommand]) -> Vec<CliTraceOutput> {
    let outputs = CliTraceClient::run(setups, commands);
    for output in &outputs {
        assert_well_formed(output);
    }
    outputs
}

#[test]
fn lean_trace_init_and_command_sequence() {
    let outputs = run_ok(
        &[StoreSetup::Init("graph.db".into(), 7)],
        &[
            cmd(7, Some("graph.db"), &["store", "clock"]),
            cmd(8, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(9, Some("graph.db"), &["node", "record", "n1", "node"]),
            cmd(10, Some("graph.db"), &["node", "list"]),
            cmd(11, None, &["--version"]),
        ],
    );
    assert_eq!(outputs[0].exit_code, 0);
    assert_eq!(outputs[0].stdout, "7");
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, "2");
    assert_eq!(outputs[2].exit_code, 0);
    assert_eq!(outputs[2].stdout, "3");
    assert_eq!(outputs[3].exit_code, 0);
    assert!(outputs[3].stdout.contains("n1"));
    assert_eq!(outputs[4].stdout, "flygraph-cli 0.1.0");
}

#[test]
fn lean_trace_store_init_via_cli_command() {
    let outputs = run_ok(
        &[StoreSetup::Missing("graph.db".into())],
        &[
            cmd(5, Some("graph.db"), &["store", "init"]),
            cmd(5, Some("graph.db"), &["store", "clock"]),
            cmd(5, None, &["--help"]),
        ],
    );
    assert_eq!(outputs[0].stdout, "graph.db");
    assert_eq!(outputs[1].stdout, "5");
    assert!(outputs[2].stdout.starts_with("flygraph-cli\n"));
}

#[test]
fn lean_trace_missing_and_corrupt_stores() {
    let missing = run_ok(
        &[StoreSetup::Missing("missing.db".into())],
        &[cmd(1, Some("missing.db"), &["store", "clock"])],
    );
    assert_eq!(missing[0].exit_code, 3);
    assert_eq!(missing[0].stderr, "NOT_FOUND: database does not exist");

    let default_missing = run_ok(&[], &[cmd(1, None, &["vocab", "list"])]);
    assert_eq!(default_missing[0].exit_code, 3);

    let corrupt = run_ok(
        &[StoreSetup::Corrupt(
            "bad.db".into(),
            "STORAGE: corrupt".into(),
        )],
        &[cmd(1, Some("bad.db"), &["store", "clock"])],
    );
    assert_eq!(corrupt[0].exit_code, 6);
    assert_eq!(corrupt[0].stderr, "STORAGE: corrupt");
}

#[test]
fn lean_trace_corrupt_message_with_separator_then_version() {
    let outputs = run_ok(
        &[StoreSetup::Corrupt("bad.db".into(), "---".into())],
        &[
            cmd(1, Some("bad.db"), &["store", "clock"]),
            cmd(1, None, &["--version"]),
        ],
    );
    assert_eq!(outputs.len(), 2);
    assert_eq!(outputs[0].exit_code, 6);
    assert_eq!(outputs[0].stderr, "---");
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, "flygraph-cli 0.1.0");
}

#[test]
fn lean_trace_init_db_separator_then_version() {
    let outputs = run_ok(
        &[StoreSetup::Missing("---".into())],
        &[
            cmd(1, Some("---"), &["store", "init"]),
            cmd(1, None, &["--version"]),
        ],
    );
    assert_eq!(outputs.len(), 2);
    assert_eq!(outputs[0].exit_code, 0);
    assert_eq!(outputs[0].stdout, "---");
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, "flygraph-cli 0.1.0");
}

#[test]
fn lean_trace_invalid_args() {
    let outputs = run_ok(
        &[],
        &[
            cmd(1, None, &[]),
            cmd(1, None, &["nope"]),
            cmd(1, None, &["store"]),
            cmd(1, None, &["store", "init", "--limit", "1"]),
            cmd(1, None, &["--help", "extra"]),
        ],
    );
    for output in outputs {
        assert_eq!(output.exit_code, 2);
        assert_eq!(output.stderr, "USAGE: invalid arguments");
    }
}

fn token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(String::new()),
        Just("flygraph.db".to_string()),
        Just("--help".to_string()),
        Just("--version".to_string()),
        Just("store".to_string()),
        Just("init".to_string()),
        Just("clock".to_string()),
        Just("vocab".to_string()),
        Just("list".to_string()),
        Just("add".to_string()),
        Just("node".to_string()),
        "[a-zA-Z0-9_.:-]{0,12}",
    ]
}

fn path_token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("flygraph.db".to_string()),
        Just("graph.db".to_string()),
        "[a-z]{1,8}\\.db",
    ]
}

fn store_setup() -> impl Strategy<Value = StoreSetup> {
    prop_oneof![
        path_token().prop_map(StoreSetup::Missing),
        (path_token(), token()).prop_map(|(path, msg)| StoreSetup::Corrupt(path, msg)),
        (path_token(), any::<i64>()).prop_map(|(path, now)| StoreSetup::Init(path, now)),
    ]
}

fn disk_store_setup() -> impl Strategy<Value = StoreSetup> {
    prop_oneof![
        path_token().prop_map(StoreSetup::Missing),
        (path_token(), token()).prop_map(|(path, msg)| StoreSetup::Corrupt(path, msg)),
        path_token().prop_map(|path| StoreSetup::Init(path, 0)),
    ]
}

fn cli_command() -> impl Strategy<Value = CliCommand> {
    (
        any::<i64>(),
        token(),
        proptest::option::of(path_token()),
        proptest::collection::vec(token(), 0..6),
    )
        .prop_map(|(clock, uuid, env_db, argv)| CliCommand {
            clock,
            uuid,
            env_db,
            argv,
        })
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 64,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn lean_trace_random_sequences_are_well_formed(
        setups in proptest::collection::vec(store_setup(), 0..4),
        commands in proptest::collection::vec(cli_command(), 0..6),
    ) {
        let outputs = CliTraceClient::run(&setups, &commands);
        prop_assert_eq!(outputs.len(), commands.len());
        for output in &outputs {
            assert_well_formed(output);
        }
    }
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 32,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    #[ignore = "enable once src/ implements CLI commands"]
    fn cli_matches_lean_trace(
        setups in proptest::collection::vec(disk_store_setup(), 0..4),
        commands in proptest::collection::vec(cli_command(), 1..6),
    ) {
        let lean = CliTraceClient::run(&setups, &commands);
        let dir = TempDir::new();
        for setup in &setups {
            apply_setup_on_disk(dir.path(), setup);
        }
        for (command, expected) in commands.iter().zip(lean.iter()) {
            let actual = run_cli_bin(
                dir.path(),
                &command.argv,
                command.env_db.as_deref(),
                command.clock,
                &command.uuid,
            );
            prop_assert_eq!(&actual, expected);
        }
    }
}
