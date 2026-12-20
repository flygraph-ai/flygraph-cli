mod common;
mod oracle;

use common::{
    CliCommand, CliTraceClient, CliTraceOutput, StoreSetup, TempDir, apply_setup_on_disk,
    assert_well_formed, run_cli_bin,
};
use proptest::prelude::*;
use proptest::strategy::BoxedStrategy;

const UUID: &str = "00000000-0000-0000-0000-000000000001";
const UUID2: &str = "00000000-0000-0000-0000-000000000002";
const UUID_UPPER: &str = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE";

fn nl(s: &str) -> String {
    format!("{s}\n")
}

fn json_error(code: &str, exit_code: u8, message: &str) -> String {
    format!("{{\"code\":\"{code}\",\"exit_code\":{exit_code},\"message\":\"{message}\"}}\n")
}

fn storage_stderr_ok(argv: &[String], stderr: &str) -> bool {
    if argv
        .windows(2)
        .any(|pair| pair[0] == "--format" && pair[1] == "text")
    {
        stderr.starts_with("STORAGE:") && stderr.ends_with('\n')
    } else {
        stderr.contains("\"code\":\"STORAGE\"") && stderr.ends_with('\n')
    }
}

fn cmd(clock: i64, env_db: Option<&str>, argv: &[&str]) -> CliCommand {
    cmd_uuid(clock, UUID, env_db, argv)
}

fn cmd_uuid(clock: i64, uuid: &str, env_db: Option<&str>, argv: &[&str]) -> CliCommand {
    CliCommand {
        clock,
        uuid: uuid.to_string(),
        env_db: env_db.map(str::to_string),
        argv: argv.iter().map(|arg| (*arg).to_string()).collect(),
    }
}

fn run_ok(setups: &[StoreSetup], commands: &[CliCommand]) -> Vec<CliTraceOutput> {
    let outputs = CliTraceClient::run(setups, commands);
    assert_eq!(oracle::run_trace(setups, commands), outputs);
    for output in &outputs {
        assert_well_formed(output);
    }
    outputs
}

fn assert_oracle_lean(setups: &[StoreSetup], commands: &[CliCommand]) -> Vec<CliTraceOutput> {
    run_ok(setups, commands)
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
    assert_eq!(outputs[0].stdout, nl("{\"last_recorded_at\":7}"));
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, nl("{\"event_id\":2}"));
    assert_eq!(outputs[2].exit_code, 0);
    assert_eq!(outputs[2].stdout, nl("{\"event_id\":3}"));
    assert_eq!(outputs[3].exit_code, 0);
    assert!(outputs[3].stdout.contains("n1"));
    assert_eq!(outputs[4].stdout, nl("flygraph 0.2.0"));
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
    assert_eq!(outputs[0].stdout, nl("{\"path\":\"graph.db\"}"));
    assert_eq!(outputs[1].stdout, nl("{\"last_recorded_at\":0}"));
    assert!(outputs[2].stdout.starts_with("flygraph\n"));
    assert!(outputs[2].stdout.contains("\ninit\n"));
}

#[test]
fn oracle_lean_top_level_init_alias() {
    let missing_default = [StoreSetup::Missing(".flygraph/flygraph.db".into())];
    let store_init = assert_oracle_lean(
        &missing_default,
        &[
            cmd(5, None, &["store", "init"]),
            cmd(5, None, &["store", "clock"]),
        ],
    );
    let top_init = assert_oracle_lean(
        &missing_default,
        &[cmd(5, None, &["init"]), cmd(5, None, &["store", "clock"])],
    );
    assert_eq!(store_init, top_init);
    assert_eq!(top_init[0].exit_code, 0);
    assert_eq!(
        top_init[0].stdout,
        nl("{\"path\":\".flygraph/flygraph.db\"}")
    );
    assert_eq!(top_init[1].exit_code, 0);
    assert_eq!(top_init[1].stdout, nl("{\"last_recorded_at\":0}"));

    let flagged_store = assert_oracle_lean(
        &[StoreSetup::Missing("alias.db".into())],
        &[
            cmd(
                7,
                None,
                &[
                    "store", "init", "--db", "alias.db", "--now", "7", "--format", "json",
                ],
            ),
            cmd(7, Some("alias.db"), &["store", "clock"]),
        ],
    );
    let flagged_init = assert_oracle_lean(
        &[StoreSetup::Missing("alias.db".into())],
        &[
            cmd(
                7,
                None,
                &["init", "--db", "alias.db", "--now", "7", "--format", "json"],
            ),
            cmd(7, Some("alias.db"), &["store", "clock"]),
        ],
    );
    assert_eq!(flagged_store, flagged_init);
    assert_eq!(flagged_init[0].exit_code, 0);
    assert_eq!(flagged_init[1].stdout, nl("{\"last_recorded_at\":0}"));
}

#[test]
fn lean_trace_missing_and_corrupt_stores() {
    let missing = run_ok(
        &[StoreSetup::Missing("missing.db".into())],
        &[cmd(1, Some("missing.db"), &["store", "clock"])],
    );
    assert_eq!(missing[0].exit_code, 3);
    assert_eq!(
        missing[0].stderr,
        json_error("NOT_FOUND", 3, "database does not exist")
    );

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
    assert_eq!(corrupt[0].stderr, json_error("STORAGE", 6, "corrupt"));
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
    assert_eq!(outputs[0].stderr, json_error("STORAGE", 6, "---"));
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, nl("flygraph 0.2.0"));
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
    assert_eq!(outputs[0].stdout, nl("{\"path\":\"---\"}"));
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[1].stdout, nl("flygraph 0.2.0"));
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
    let messages = [
        "missing command",
        "unknown command: nope",
        "missing argument: action",
        "flag not allowed: --limit",
        "unknown command: extra",
    ];
    for (output, message) in outputs.iter().zip(messages) {
        assert_eq!(output.exit_code, 2);
        assert_eq!(output.stderr, json_error("USAGE", 2, message));
    }
}

fn lifecycle_text_commands() -> Vec<CliCommand> {
    vec![
        cmd(1, Some("graph.db"), &["store", "clock"]),
        cmd(1, Some("graph.db"), &["store", "init"]),
        cmd(2, Some("graph.db"), &["store", "clock"]),
        cmd(3, Some("graph.db"), &["vocab", "add", "node"]),
        cmd(4, Some("graph.db"), &["vocab", "add", "link"]),
        cmd(5, Some("graph.db"), &["vocab", "list"]),
        cmd(6, Some("graph.db"), &["node", "record", "n1", "node"]),
        cmd(7, Some("graph.db"), &["node", "record", "n2", "node"]),
        cmd(8, Some("graph.db"), &["node", "get", "n1"]),
        cmd(9, Some("graph.db"), &["node", "list"]),
        cmd(10, Some("graph.db"), &["node", "unclaimed"]),
        cmd(11, Some("graph.db"), &["node", "history", "n1"]),
        cmd(
            12,
            Some("graph.db"),
            &["edge", "record", "e1", "n1", "n2", "link"],
        ),
        cmd(13, Some("graph.db"), &["edge", "get", "e1"]),
        cmd(14, Some("graph.db"), &["edge", "list"]),
        cmd(15, Some("graph.db"), &["edge", "list", "--from", "n1"]),
        cmd(16, Some("graph.db"), &["edge", "list", "--to", "n2"]),
        cmd_uuid(
            17,
            UUID,
            Some("graph.db"),
            &[
                "claim",
                "acquire",
                "n1",
                "alice",
                "--ttl",
                "20",
                "--claim-id",
                UUID,
            ],
        ),
        cmd(18, Some("graph.db"), &["claim", "list"]),
        cmd(19, Some("graph.db"), &["claim", "get", "n1"]),
        cmd(20, Some("graph.db"), &["claim", "history", "n1"]),
        cmd(21, Some("graph.db"), &["event", "list"]),
        cmd(
            22,
            Some("graph.db"),
            &["event", "list", "--after", "1", "--limit", "2"],
        ),
        cmd_uuid(
            23,
            UUID2,
            Some("graph.db"),
            &["claim", "transfer", UUID, "bob", "--ttl", "20"],
        ),
        cmd(24, Some("graph.db"), &["claim", "retire", UUID2]),
        cmd(25, Some("graph.db"), &["edge", "retire", "e1", "n1", "n2"]),
        cmd(26, Some("graph.db"), &["node", "retire", "n2"]),
        cmd(27, Some("graph.db"), &["vocab", "retire", "link"]),
        cmd(28, None, &["--help"]),
        cmd(29, None, &["--version"]),
        cmd(30, Some("graph.db"), &["nope"]),
        cmd(31, Some("missing.db"), &["store", "clock"]),
        cmd_uuid(
            32,
            "00000000-0000-0000-0000-000000000003",
            Some("graph.db"),
            &["claim", "acquire", "n1", "alice", "--ttl", "5"],
        ),
        cmd_uuid(
            33,
            "00000000-0000-0000-0000-000000000004",
            Some("graph.db"),
            &["claim", "acquire", "n1", "bob", "--ttl", "5"],
        ),
        cmd(34, Some("graph.db"), &["vocab", "add", "flygraph:bad"]),
        cmd(35, Some("bad.db"), &["store", "clock"]),
    ]
}

fn with_format(commands: &[CliCommand], format: &str) -> Vec<CliCommand> {
    commands
        .iter()
        .map(|command| format_command(command, format))
        .collect()
}

fn format_command(command: &CliCommand, format: &str) -> CliCommand {
    let mut next = command.clone();
    if next.argv.first().map(String::as_str) == Some("--help")
        || next.argv.first().map(String::as_str) == Some("--version")
        || next.argv.first().map(String::as_str) == Some("nope")
    {
        return next;
    }
    next.argv.push("--format".to_string());
    next.argv.push(format.to_string());
    next
}

fn lifecycle_setups() -> Vec<StoreSetup> {
    vec![
        StoreSetup::Missing("graph.db".into()),
        StoreSetup::Missing("missing.db".into()),
        StoreSetup::Corrupt("bad.db".into(), "STORAGE: corrupt".into()),
    ]
}

fn collect_exit_codes(outputs: &[CliTraceOutput]) -> Vec<u8> {
    let mut codes: Vec<u8> = outputs.iter().map(|o| o.exit_code).collect();
    codes.sort_unstable();
    codes.dedup();
    codes
}

#[test]
fn oracle_lean_full_lifecycle_text_and_json() {
    let setups = lifecycle_setups();
    let commands = lifecycle_text_commands();
    let default_out = assert_oracle_lean(&setups, &commands);
    assert_eq!(collect_exit_codes(&default_out), vec![0, 2, 3, 4, 5, 6]);
    let text = with_format(&commands, "text");
    let text_out = assert_oracle_lean(&setups, &text);
    assert_eq!(collect_exit_codes(&text_out), vec![0, 2, 3, 4, 5, 6]);
    let json = with_format(&commands, "json");
    let json_out = assert_oracle_lean(&setups, &json);
    assert_eq!(collect_exit_codes(&json_out), vec![0, 2, 3, 4, 5, 6]);
    assert_eq!(default_out, json_out);
}

#[test]
fn oracle_lean_db_resolution_and_store_init() {
    let outputs = assert_oracle_lean(
        &[
            StoreSetup::Init("flag.db".into(), 3),
            StoreSetup::Init("env.db".into(), 4),
            StoreSetup::Init(".flygraph/flygraph.db".into(), 5),
            StoreSetup::Missing("new.db".into()),
            StoreSetup::Corrupt("bad.db".into(), "STORAGE: corrupt".into()),
        ],
        &[
            cmd(9, Some("env.db"), &["store", "clock", "--db", "flag.db"]),
            cmd(9, Some("env.db"), &["store", "clock"]),
            cmd(9, None, &["store", "clock"]),
            cmd(9, None, &["store", "clock", "--db", ""]),
            cmd(9, None, &["store", "clock", "--db", "--foo"]),
            cmd(1, Some("new.db"), &["store", "init"]),
            cmd(1, Some("new.db"), &["store", "init"]),
            cmd(1, Some("flag.db"), &["store", "init"]),
            cmd(1, Some("bad.db"), &["store", "init"]),
            cmd(1, Some("missing-other.db"), &["vocab", "list"]),
        ],
    );
    assert_db_resolution(&outputs);
}

fn assert_db_resolution(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[0].stdout, nl("{\"last_recorded_at\":3}"));
    assert_eq!(outputs[1].stdout, nl("{\"last_recorded_at\":4}"));
    assert_eq!(outputs[2].stdout, nl("{\"last_recorded_at\":5}"));
    assert_eq!(outputs[3].exit_code, 2);
    assert_eq!(outputs[4].exit_code, 2);
    assert_store_init_slots(outputs);
}

fn assert_store_init_slots(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[5].stdout, nl("{\"path\":\"new.db\"}"));
    assert_eq!(outputs[6].stdout, nl("{\"path\":\"new.db\"}"));
    assert_eq!(outputs[7].stdout, nl("{\"path\":\"flag.db\"}"));
    assert_eq!(outputs[8].exit_code, 6);
    assert_eq!(outputs[9].exit_code, 3);
}

#[test]
fn oracle_lean_timestamp_and_i64_boundaries() {
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["store", "clock", "--now", "1_0"]),
            cmd(
                1,
                Some("graph.db"),
                &["store", "clock", "--now", "-9223372036854775808"],
            ),
            cmd(
                1,
                Some("graph.db"),
                &["store", "clock", "--now", "9223372036854775807"],
            ),
            cmd(
                1,
                Some("graph.db"),
                &["store", "clock", "--now", "9223372036854775808"],
            ),
            cmd(
                1,
                Some("graph.db"),
                &["store", "clock", "--now", "-9223372036854775809"],
            ),
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(1, Some("graph.db"), &["node", "record", "n1", "node"]),
            cmd(
                i64::MAX,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--ttl", "1"],
            ),
            cmd(
                2,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--ttl", "0"],
            ),
            cmd(
                2,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--ttl", "-1"],
            ),
            cmd(
                2,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--expires-at", "2"],
            ),
            cmd(
                2,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--expires-at",
                    "10",
                    "--ttl",
                    "1",
                ],
            ),
            cmd(
                2,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--expires-at", "10"],
            ),
        ],
    );
    assert_timestamp_bounds(&outputs);
}

fn assert_timestamp_bounds(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[0].exit_code, 0);
    assert_eq!(outputs[0].stdout, nl("{\"last_recorded_at\":0}"));
    assert_eq!(outputs[3].exit_code, 2);
    assert_eq!(outputs[4].exit_code, 2);
    assert_eq!(outputs[7].exit_code, 2);
    assert_eq!(
        outputs[7].stderr,
        json_error("USAGE", 2, "now + ttl overflow")
    );
    assert_expiry_failures(outputs);
}

fn assert_expiry_failures(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[8].exit_code, 5);
    assert_eq!(outputs[9].exit_code, 5);
    assert_eq!(outputs[10].exit_code, 5);
    assert_eq!(outputs[11].exit_code, 2);
    assert_eq!(outputs[12].exit_code, 0);
}

#[test]
fn oracle_lean_limit_and_after_bounds() {
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["node", "list", "--limit", "0"]),
            cmd(1, Some("graph.db"), &["node", "list", "--limit", "1"]),
            cmd(
                1,
                Some("graph.db"),
                &["node", "list", "--limit", "4294967295"],
            ),
            cmd(
                1,
                Some("graph.db"),
                &["node", "list", "--limit", "4294967296"],
            ),
            cmd(1, Some("graph.db"), &["node", "list", "--limit", "-1"]),
            cmd(1, Some("graph.db"), &["event", "list", "--after", "0"]),
            cmd(
                1,
                Some("graph.db"),
                &["event", "list", "--after", "9223372036854775807"],
            ),
            cmd(1, Some("graph.db"), &["event", "list", "--after", "-1"]),
        ],
    );
    assert_eq!(outputs[0].exit_code, 0);
    assert_eq!(outputs[1].exit_code, 0);
    assert_eq!(outputs[2].exit_code, 0);
    assert_eq!(outputs[3].exit_code, 2);
    assert_eq!(outputs[4].exit_code, 2);
    assert_eq!(outputs[5].exit_code, 0);
    assert_eq!(outputs[6].exit_code, 0);
    assert_eq!(outputs[7].exit_code, 2);
}

#[test]
fn oracle_lean_uuid_validation() {
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(1, Some("graph.db"), &["node", "record", "n1", "node"]),
            cmd(
                2,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--ttl",
                    "10",
                    "--claim-id",
                    UUID_UPPER,
                ],
            ),
            cmd(3, Some("graph.db"), &["claim", "retire", UUID_UPPER]),
            cmd(
                4,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--ttl",
                    "10",
                    "--claim-id",
                    "00000000-0000-0000-0000-00000000000",
                ],
            ),
            cmd(
                4,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--ttl",
                    "10",
                    "--claim-id",
                    "00000000-0000-0000-0000-0000000000011",
                ],
            ),
            cmd(
                4,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--ttl",
                    "10",
                    "--claim-id",
                    "000000000-000-0000-0000-000000000001",
                ],
            ),
            cmd(
                4,
                Some("graph.db"),
                &[
                    "claim",
                    "acquire",
                    "n1",
                    "alice",
                    "--ttl",
                    "10",
                    "--claim-id",
                    "00000000-0000-0000-0000-00000000000g",
                ],
            ),
            cmd(4, Some("graph.db"), &["claim", "retire", "not-a-uuid"]),
            cmd(
                4,
                Some("graph.db"),
                &["claim", "transfer", "not-a-uuid", "bob", "--ttl", "10"],
            ),
            cmd_uuid(
                5,
                UUID2,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--ttl", "10"],
            ),
            cmd(6, Some("graph.db"), &["claim", "retire", UUID2]),
            cmd(7, Some("graph.db"), &["claim", "history", "n1"]),
        ],
    );
    assert_uuid_outcomes(&outputs);
}

fn assert_uuid_outcomes(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[2].exit_code, 0);
    assert_eq!(outputs[3].exit_code, 0);
    assert_uuid_rejections(outputs);
    assert_eq!(outputs[10].exit_code, 0);
    assert_eq!(outputs[11].exit_code, 0);
    assert!(
        outputs[12]
            .stdout
            .contains("aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
    );
    assert!(!outputs[12].stdout.contains(UUID_UPPER));
}

#[test]
fn oracle_lean_fresh_uuid_non_hex_uppercase() {
    let fresh = "ZZZZZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZZZZZZZZZ";
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(1, Some("graph.db"), &["node", "record", "n1", "node"]),
            cmd_uuid(
                2,
                fresh,
                Some("graph.db"),
                &["claim", "acquire", "n1", "alice", "--ttl", "10"],
            ),
            cmd(3, Some("graph.db"), &["claim", "history", "n1"]),
        ],
    );
    assert_eq!(outputs[2].exit_code, 0);
    assert!(outputs[3].stdout.contains(fresh));
}

fn assert_uuid_rejections(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[4].exit_code, 2);
    assert_eq!(outputs[5].exit_code, 2);
    assert_eq!(outputs[6].exit_code, 2);
    assert_eq!(outputs[7].exit_code, 2);
    assert_eq!(outputs[8].exit_code, 2);
    assert_eq!(outputs[9].exit_code, 2);
}

#[test]
fn oracle_lean_flag_repetition_and_values() {
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(1, Some("graph.db"), &["vocab", "add", "link"]),
            cmd(
                2,
                Some("graph.db"),
                &["node", "record", "n1", "node", "--value", ""],
            ),
            cmd(
                3,
                Some("graph.db"),
                &["node", "record", "n1", "link", "--value", "--not-a-flag"],
            ),
            cmd(
                4,
                Some("graph.db"),
                &[
                    "node",
                    "list",
                    "--all-of",
                    "node",
                    "--all-of",
                    "link",
                    "--none-of",
                    "flygraph:retired",
                ],
            ),
            cmd(
                5,
                Some("graph.db"),
                &["store", "clock", "--db", "graph.db", "--db", "graph.db"],
            ),
            cmd(
                5,
                Some("graph.db"),
                &["edge", "list", "--from", "n1", "--to", "n1"],
            ),
            cmd(5, Some("graph.db"), &["node", "list", "--all-of", "--foo"]),
        ],
    );
    assert_eq!(outputs[2].exit_code, 0);
    assert_eq!(outputs[3].exit_code, 0);
    assert_eq!(outputs[4].exit_code, 0);
    assert_eq!(outputs[5].exit_code, 2);
    assert_eq!(outputs[6].exit_code, 2);
    assert_eq!(outputs[7].exit_code, 2);
}

#[test]
fn oracle_lean_quoting_escaping_and_delimiters() {
    let value = "quote\" slash\\ nl\n cr\r tab\t ctl\u{0001} --- utf8 café";
    let outputs = assert_oracle_lean(
        &[StoreSetup::Init("graph.db".into(), 0)],
        &[
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(
                2,
                Some("graph.db"),
                &["node", "record", "n1", "node", "--value", value],
            ),
            cmd(
                3,
                Some("graph.db"),
                &["node", "get", "n1", "--format", "text"],
            ),
            cmd(4, Some("graph.db"), &["node", "get", "n1"]),
            cmd(
                5,
                Some("graph.db"),
                &["node", "get", "n1", "--format", "json"],
            ),
            cmd(6, Some("graph.db"), &["event", "list", "--format", "text"]),
            cmd(7, Some("graph.db"), &["event", "list"]),
            cmd(8, Some("graph.db"), &["event", "list", "--format", "json"]),
        ],
    );
    assert_eq!(outputs[2].exit_code, 0);
    assert!(outputs[2].stdout.contains(value));
    assert_eq!(outputs[3].exit_code, 0);
    assert_eq!(outputs[3].stdout, outputs[4].stdout);
    assert!(outputs[3].stdout.contains("\\n"));
    assert!(outputs[3].stdout.contains("\\u0001"));
    assert_eq!(outputs[5].exit_code, 0);
    assert_eq!(outputs[6].exit_code, 0);
    assert_eq!(outputs[6].stdout, outputs[7].stdout);
}

fn token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(String::new()),
        Just(".flygraph/flygraph.db".to_string()),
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
        Just(".flygraph/flygraph.db".to_string()),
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

fn disk_corrupt_bytes() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("not-sqlite".to_string()),
        Just("STORAGE: corrupt".to_string()),
        "[A-Za-z][A-Za-z0-9._-]{0,15}",
    ]
}

fn disk_store_setup() -> impl Strategy<Value = StoreSetup> {
    prop_oneof![
        shared_db_path().prop_map(StoreSetup::Missing),
        (shared_db_path(), disk_corrupt_bytes())
            .prop_map(|(path, msg)| StoreSetup::Corrupt(path, msg)),
        shared_db_path().prop_map(|path| StoreSetup::Init(path, 0)),
    ]
    .boxed()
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

fn shared_db_path() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(".flygraph/flygraph.db".to_string()),
        Just("graph.db".to_string()),
        Just("alt.db".to_string()),
    ]
}

fn shared_kind() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("node".to_string()),
        Just("link".to_string()),
        Just("flygraph:bad".to_string()),
        Just("flygraph:retired".to_string()),
        Just("flygraph:lease".to_string()),
    ]
}

fn shared_node() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("n1".to_string()),
        Just("n2".to_string()),
        Just("n3".to_string()),
    ]
}

fn shared_edge() -> impl Strategy<Value = String> {
    prop_oneof![Just("e1".to_string()), Just("e2".to_string())]
}

fn shared_holder() -> impl Strategy<Value = String> {
    prop_oneof![Just("alice".to_string()), Just("bob".to_string())]
}

fn shared_uuid() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(UUID.to_string()),
        Just(UUID2.to_string()),
        Just(UUID_UPPER.to_string()),
        Just("00000000-0000-0000-0000-00000000000".to_string()),
        Just("00000000-0000-0000-0000-00000000000g".to_string()),
        Just("000000000000000000000000000000000001".to_string()),
    ]
}

fn structured_setup() -> impl Strategy<Value = StoreSetup> {
    prop_oneof![
        shared_db_path().prop_map(StoreSetup::Missing),
        (shared_db_path(), corrupt_message())
            .prop_map(|(path, msg)| StoreSetup::Corrupt(path, msg)),
        (shared_db_path(), -2i64..12).prop_map(|(path, now)| StoreSetup::Init(path, now)),
    ]
    .boxed()
}

fn corrupt_message() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("STORAGE: corrupt".to_string()),
        Just("---".to_string()),
        Just("bad\nstore".to_string()),
    ]
}

fn maybe_format(argv: Vec<String>) -> impl Strategy<Value = Vec<String>> {
    prop_oneof![
        Just(argv.clone()),
        Just(with_flag(argv.clone(), "--format", "text")),
        Just(with_flag(argv, "--format", "json")),
    ]
    .boxed()
}

fn with_flag(mut argv: Vec<String>, flag: &str, value: &str) -> Vec<String> {
    argv.push(flag.to_string());
    argv.push(value.to_string());
    argv
}

fn structured_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        Just(vec!["--help".to_string()]),
        Just(vec!["--version".to_string()]),
        structured_store_argv(),
        structured_vocab_argv(),
        structured_node_argv(),
        structured_edge_argv(),
        structured_claim_argv(),
        structured_event_argv(),
    ]
    .boxed()
}

fn structured_store_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        Just(vec!["store".to_string(), "init".to_string()]),
        Just(vec!["init".to_string()]),
        Just(vec!["store".to_string(), "clock".to_string()]),
        shared_db_path().prop_map(|db| vec![
            "store".to_string(),
            "clock".to_string(),
            "--db".to_string(),
            db
        ]),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_vocab_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        Just(vec!["vocab".to_string(), "list".to_string()]),
        shared_kind().prop_map(|k| vec!["vocab".to_string(), "add".to_string(), k]),
        shared_kind().prop_map(|k| vec!["vocab".to_string(), "retire".to_string(), k]),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_node_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        (shared_node(), shared_kind())
            .prop_map(|(n, k)| { vec!["node".to_string(), "record".to_string(), n, k,] }),
        (shared_node(), shared_kind(), token()).prop_map(|(n, k, v)| {
            vec![
                "node".to_string(),
                "record".to_string(),
                n,
                k,
                "--value".to_string(),
                v,
            ]
        }),
        shared_node().prop_map(|n| vec!["node".to_string(), "retire".to_string(), n]),
        shared_node().prop_map(|n| vec!["node".to_string(), "get".to_string(), n]),
        Just(vec!["node".to_string(), "list".to_string()]),
        shared_kind().prop_map(|k| {
            vec![
                "node".to_string(),
                "list".to_string(),
                "--all-of".to_string(),
                k,
            ]
        }),
        shared_kind().prop_map(|k| {
            vec![
                "node".to_string(),
                "list".to_string(),
                "--none-of".to_string(),
                k,
            ]
        }),
        Just(vec!["node".to_string(), "unclaimed".to_string()]),
        Just(vec!["node".to_string(), "ready".to_string()]),
        Just(vec!["ready".to_string()]),
        shared_kind().prop_map(|k| {
            vec![
                "node".to_string(),
                "ready".to_string(),
                "--depends-on".to_string(),
                k,
            ]
        }),
        (shared_kind(), shared_kind()).prop_map(|(d, k)| {
            vec![
                "ready".to_string(),
                "--depends-on".to_string(),
                d,
                "--done-kind".to_string(),
                k,
            ]
        }),
        Just(vec![
            "node".to_string(),
            "list".to_string(),
            "--view".to_string(),
            "nodes".to_string()
        ]),
        shared_node().prop_map(|n| {
            vec![
                "node".to_string(),
                "get".to_string(),
                n,
                "--view".to_string(),
                "nodes".to_string(),
            ]
        }),
        shared_node().prop_map(|n| vec!["node".to_string(), "history".to_string(), n]),
        Just(vec![
            "node".to_string(),
            "list".to_string(),
            "--limit".to_string(),
            "1".to_string()
        ]),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_edge_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        (shared_edge(), shared_node(), shared_node(), shared_kind()).prop_map(|(e, s, d, k)| {
            vec!["edge".to_string(), "record".to_string(), e, s, d, k]
        }),
        (shared_edge(), shared_node(), shared_node())
            .prop_map(|(e, s, d)| { vec!["edge".to_string(), "retire".to_string(), e, s, d,] }),
        shared_edge().prop_map(|e| vec!["edge".to_string(), "get".to_string(), e]),
        Just(vec!["edge".to_string(), "list".to_string()]),
        shared_node().prop_map(|n| {
            vec![
                "edge".to_string(),
                "list".to_string(),
                "--from".to_string(),
                n,
            ]
        }),
        shared_node().prop_map(|n| {
            vec![
                "edge".to_string(),
                "list".to_string(),
                "--to".to_string(),
                n,
            ]
        }),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_claim_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        (shared_node(), shared_holder()).prop_map(|(n, h)| {
            vec![
                "claim".to_string(),
                "acquire".to_string(),
                n,
                h,
                "--ttl".to_string(),
                "8".to_string(),
            ]
        }),
        (shared_node(), shared_holder(), shared_uuid()).prop_map(|(n, h, cid)| {
            vec![
                "claim".to_string(),
                "acquire".to_string(),
                n,
                h,
                "--expires-at".to_string(),
                "20".to_string(),
                "--claim-id".to_string(),
                cid,
            ]
        }),
        shared_uuid().prop_map(|cid| vec!["claim".to_string(), "retire".to_string(), cid]),
        (shared_uuid(), shared_holder()).prop_map(|(cid, h)| {
            vec![
                "claim".to_string(),
                "transfer".to_string(),
                cid,
                h,
                "--ttl".to_string(),
                "8".to_string(),
            ]
        }),
        Just(vec!["claim".to_string(), "list".to_string()]),
        shared_node().prop_map(|n| vec!["claim".to_string(), "get".to_string(), n]),
        shared_node().prop_map(|n| vec!["claim".to_string(), "history".to_string(), n]),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_event_argv() -> BoxedStrategy<Vec<String>> {
    prop_oneof![
        Just(vec!["event".to_string(), "list".to_string()]),
        Just(vec![
            "event".to_string(),
            "list".to_string(),
            "--after".to_string(),
            "0".to_string(),
            "--limit".to_string(),
            "2".to_string()
        ]),
        Just(vec![
            "event".to_string(),
            "list".to_string(),
            "--now".to_string(),
            "1_0".to_string()
        ]),
    ]
    .prop_flat_map(maybe_format)
    .boxed()
}

fn structured_command() -> BoxedStrategy<CliCommand> {
    (
        -2i64..16,
        shared_uuid(),
        proptest::option::of(shared_db_path()),
        structured_argv(),
    )
        .prop_map(|(clock, uuid, env_db, argv)| CliCommand {
            clock,
            uuid,
            env_db,
            argv,
        })
        .boxed()
}

fn disk_fresh_uuid() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(UUID.to_string()),
        Just(UUID2.to_string()),
        Just(UUID_UPPER.to_string()),
    ]
}

fn disk_structured_command() -> BoxedStrategy<CliCommand> {
    (
        -2i64..16,
        disk_fresh_uuid(),
        proptest::option::of(shared_db_path()),
        structured_argv(),
    )
        .prop_map(|(clock, uuid, env_db, argv)| CliCommand {
            clock,
            uuid,
            env_db,
            argv,
        })
        .boxed()
}

fn adversarial_token() -> impl Strategy<Value = String> {
    prop_oneof![
        Just(String::new()),
        Just("--foo".to_string()),
        Just("---".to_string()),
        Just("--db".to_string()),
        Just("--now".to_string()),
        Just("--format".to_string()),
        Just("--value".to_string()),
        Just("--limit".to_string()),
        Just("--claim-id".to_string()),
        Just("1_0".to_string()),
        Just("-1_000".to_string()),
        Just("4294967296".to_string()),
        Just("9223372036854775808".to_string()),
        Just("-1".to_string()),
        Just("not-a-uuid".to_string()),
        Just("\"".to_string()),
        Just("\\".to_string()),
        Just("\n".to_string()),
        Just("\t".to_string()),
        Just("\u{0001}".to_string()),
        Just("café".to_string()),
        Just("store".to_string()),
        Just("init".to_string()),
        Just("claim".to_string()),
        Just("acquire".to_string()),
        token(),
        shared_uuid(),
    ]
}

fn adversarial_command() -> BoxedStrategy<CliCommand> {
    (
        any::<i64>(),
        adversarial_token(),
        proptest::option::of(adversarial_token()),
        proptest::collection::vec(adversarial_token(), 0..8),
    )
        .prop_map(|(clock, uuid, env_db, argv)| CliCommand {
            clock,
            uuid,
            env_db,
            argv,
        })
        .boxed()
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
        cases: 128,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn oracle_matches_lean_trace_structured(
        setups in proptest::collection::vec(structured_setup(), 0..4),
        commands in proptest::collection::vec(structured_command(), 1..11),
    ) {
        prop_assert_eq!(
            oracle::run_trace(&setups, &commands),
            CliTraceClient::run(&setups, &commands)
        );
    }

    #[test]
    fn oracle_matches_init_alias(
        clock in -2i64..16,
        db in proptest::option::of(shared_db_path()),
        format in proptest::option::of(prop_oneof![Just("text"), Just("json")]),
        now in proptest::option::of(-2i64..16),
    ) {
        let mut store_argv = vec!["store".to_string(), "init".to_string()];
        let mut init_argv = vec!["init".to_string()];
        if let Some(path) = &db {
            store_argv.push("--db".to_string());
            store_argv.push(path.clone());
            init_argv.push("--db".to_string());
            init_argv.push(path.clone());
        }
        if let Some(t) = now {
            store_argv.push("--now".to_string());
            store_argv.push(t.to_string());
            init_argv.push("--now".to_string());
            init_argv.push(t.to_string());
        }
        if let Some(fmt) = format {
            store_argv.push("--format".to_string());
            store_argv.push(fmt.to_string());
            init_argv.push("--format".to_string());
            init_argv.push(fmt.to_string());
        }
        let path = db.clone().unwrap_or_else(|| ".flygraph/flygraph.db".to_string());
        let setups = [StoreSetup::Missing(path.clone())];
        let clock_argv = vec!["store".to_string(), "clock".to_string()];
        let store_cmds = [
            CliCommand {
                clock,
                uuid: UUID.to_string(),
                env_db: None,
                argv: store_argv,
            },
            CliCommand {
                clock,
                uuid: UUID.to_string(),
                env_db: Some(path.clone()),
                argv: clock_argv.clone(),
            },
        ];
        let init_cmds = [
            CliCommand {
                clock,
                uuid: UUID.to_string(),
                env_db: None,
                argv: init_argv,
            },
            CliCommand {
                clock,
                uuid: UUID.to_string(),
                env_db: Some(path),
                argv: clock_argv,
            },
        ];
        let lean_store = CliTraceClient::run(&setups, &store_cmds);
        let lean_init = CliTraceClient::run(&setups, &init_cmds);
        prop_assert_eq!(&lean_store, &lean_init);
        prop_assert_eq!(oracle::run_trace(&setups, &store_cmds), lean_store);
        prop_assert_eq!(oracle::run_trace(&setups, &init_cmds), lean_init.clone());
        prop_assert_eq!(lean_init[1].stdout.as_str(), "{\"last_recorded_at\":0}\n");
    }

    #[test]
    fn oracle_matches_lean_trace_adversarial_tokens(
        setups in proptest::collection::vec(structured_setup(), 0..4),
        commands in proptest::collection::vec(adversarial_command(), 0..9),
    ) {
        prop_assert_eq!(
            oracle::run_trace(&setups, &commands),
            CliTraceClient::run(&setups, &commands)
        );
    }
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 32,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn cli_matches_lean_trace(
        setups in proptest::collection::vec(disk_store_setup(), 0..4),
        commands in proptest::collection::vec(disk_structured_command(), 1..11),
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
            if expected.exit_code == 6 {
                prop_assert_eq!(actual.exit_code, 6);
                prop_assert!(actual.stdout.is_empty());
                prop_assert!(storage_stderr_ok(&command.argv, &actual.stderr));
            } else {
                prop_assert_eq!(&actual, expected);
            }
        }
    }
}

#[test]
fn lean_trace_specific_usage_and_cli_ergonomics() {
    let outputs = run_ok(
        &[StoreSetup::Init("graph.db".into(), 1)],
        &[
            cmd(1, Some("graph.db"), &["--bogus"]),
            cmd(
                1,
                Some("graph.db"),
                &["vocab", "list", "--db", "a.db", "--db", "b.db"],
            ),
            cmd(1, Some("graph.db"), &["claim", "acquire", "n1", "agent-1"]),
            cmd(1, Some("graph.db"), &["store", "clock", "--format=json"]),
            cmd(1, None, &["--db", "graph.db", "store", "clock"]),
            cmd(1, Some("graph.db"), &["-h"]),
            cmd(1, Some("graph.db"), &["-V"]),
            cmd(1, Some("graph.db"), &["help", "claim", "acquire"]),
            cmd(
                1,
                Some("graph.db"),
                &["node", "list", "--format", "text", "--help"],
            ),
            cmd(
                1,
                Some("graph.db"),
                &["--db", "a", "store", "clock", "--db", "b"],
            ),
            cmd(1, Some("graph.db"), &["vocab", "add", "node"]),
            cmd(
                2,
                Some("graph.db"),
                &["node", "record", "n1", "node", "--value", "--a=b"],
            ),
        ],
    );
    assert_eq!(
        outputs[0].stderr,
        json_error("USAGE", 2, "unknown flag: --bogus")
    );
    assert_eq!(
        outputs[1].stderr,
        json_error("USAGE", 2, "duplicate flag: --db")
    );
    assert_eq!(
        outputs[2].stderr,
        json_error("USAGE", 2, "missing required flag: --ttl or --expires-at")
    );
    assert_ergonomic_outputs(&outputs);
}

fn assert_ergonomic_outputs(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[3].exit_code, 0);
    assert_eq!(outputs[4].exit_code, 0);
    assert!(outputs[5].stdout.contains("\n-h\n"));
    assert_eq!(outputs[6].stdout, nl("flygraph 0.2.0"));
    assert!(
        outputs[7]
            .stdout
            .contains("exactly one of --ttl <i64> or --expires-at <i64> is required")
    );
    assert!(outputs[8].stdout.starts_with("node list\n"));
    assert_eq!(
        outputs[9].stderr,
        json_error("USAGE", 2, "duplicate flag: --db")
    );
    assert_eq!(outputs[10].exit_code, 0);
    assert_eq!(outputs[11].exit_code, 0);
}

proptest! {
    #![proptest_config(ProptestConfig {
        cases: 16,
        failure_persistence: None,
        ..ProptestConfig::default()
    })]

    #[test]
    fn oracle_lean_flag_equals_and_leading_db(path in "[a-z]{1,6}\\.db") {
        let spaced = assert_oracle_lean(
            &[StoreSetup::Missing(path.clone())],
            &[
                cmd(1, None, &["init", "--db", &path]),
                cmd(1, None, &["store", "clock", "--db", &path]),
            ],
        );
        let equals = assert_oracle_lean(
            &[StoreSetup::Missing(path.clone())],
            &[
                cmd(1, None, &["init", &format!("--db={path}")]),
                cmd(1, None, &[&format!("--db={path}"), "store", "clock"]),
            ],
        );
        prop_assert_eq!(spaced, equals);
    }
}

fn ready_setup_commands() -> Vec<CliCommand> {
    vec![
        cmd(2, Some("graph.db"), &["vocab", "add", "check"]),
        cmd(3, Some("graph.db"), &["vocab", "add", "pass"]),
        cmd(4, Some("graph.db"), &["vocab", "add", "depends"]),
        cmd(5, Some("graph.db"), &["node", "record", "a", "check"]),
        cmd(6, Some("graph.db"), &["node", "record", "b", "check"]),
        cmd(7, Some("graph.db"), &["node", "record", "c", "check"]),
        cmd(
            8,
            Some("graph.db"),
            &["edge", "record", "e1", "b", "a", "depends"],
        ),
        cmd(
            9,
            Some("graph.db"),
            &["edge", "record", "e2", "a", "a", "depends"],
        ),
    ]
}

#[test]
fn lean_trace_ready_alias_cycles_limit_and_view() {
    let mut commands = ready_setup_commands();
    commands.extend(ready_query_commands());
    let outputs = run_ok(&[StoreSetup::Init("graph.db".into(), 1)], &commands);
    assert_ready_trace_outputs(&outputs);
}

fn ready_query_commands() -> Vec<CliCommand> {
    vec![
        cmd(
            10,
            Some("graph.db"),
            &[
                "node",
                "ready",
                "--depends-on",
                "depends",
                "--done-kind",
                "pass",
            ],
        ),
        cmd(
            11,
            Some("graph.db"),
            &["ready", "--depends-on", "depends", "--done-kind", "pass"],
        ),
        cmd(12, Some("graph.db"), &["node", "record", "a", "pass"]),
        cmd(
            13,
            Some("graph.db"),
            &[
                "node",
                "ready",
                "--depends-on",
                "depends",
                "--done-kind",
                "pass",
                "--limit",
                "1",
            ],
        ),
        cmd(
            14,
            Some("graph.db"),
            &["edge", "record", "e3", "b", "c", "depends"],
        ),
        cmd(
            15,
            Some("graph.db"),
            &["edge", "record", "e4", "c", "b", "depends"],
        ),
        cmd(
            16,
            Some("graph.db"),
            &[
                "node",
                "ready",
                "--depends-on",
                "depends",
                "--done-kind",
                "pass",
            ],
        ),
        cmd(17, Some("graph.db"), &["node", "retire", "a"]),
        cmd(
            18,
            Some("graph.db"),
            &[
                "node",
                "ready",
                "--depends-on",
                "depends",
                "--done-kind",
                "pass",
            ],
        ),
        cmd(
            19,
            Some("graph.db"),
            &["node", "get", "b", "--view", "nodes"],
        ),
        cmd(
            20,
            Some("graph.db"),
            &["node", "list", "--view", "nodes", "--format", "text"],
        ),
        cmd(
            21,
            Some("graph.db"),
            &["node", "history", "b", "--view", "nodes"],
        ),
        cmd(22, Some("graph.db"), &["node", "list", "--view", "tree"]),
        cmd(23, None, &["ready", "--help"]),
        cmd(24, None, &["--version"]),
    ]
}

fn assert_ready_trace_outputs(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[8].exit_code, 0);
    assert_eq!(outputs[8].stdout, outputs[9].stdout);
    assert!(outputs[8].stdout.contains("\"node_id\":\"c\""));
    assert!(!outputs[8].stdout.contains("\"node_id\":\"a\""));
    assert!(!outputs[8].stdout.contains("\"node_id\":\"b\""));
    assert_eq!(outputs[11].exit_code, 0);
    assert!(outputs[11].stdout.contains("\"node_id\":\"a\""));
    assert!(!outputs[11].stdout.contains("\"node_id\":\"b\""));
    assert_ready_cycle_and_view(outputs);
}

fn assert_ready_cycle_and_view(outputs: &[CliTraceOutput]) {
    assert_ready_cycle_outputs(outputs);
    assert_view_trace_outputs(outputs);
}

fn assert_ready_cycle_outputs(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[14].exit_code, 0);
    assert!(!outputs[14].stdout.contains("\"node_id\":\"b\""));
    assert!(!outputs[14].stdout.contains("\"node_id\":\"c\""));
    assert_eq!(outputs[16].exit_code, 0);
    assert!(!outputs[16].stdout.contains("\"node_id\":\"b\""));
    assert!(!outputs[16].stdout.contains("\"node_id\":\"c\""));
}

fn assert_view_trace_outputs(outputs: &[CliTraceOutput]) {
    assert_eq!(outputs[17].exit_code, 0);
    assert!(outputs[17].stdout.contains("\"kinds\":["));
    assert_eq!(outputs[19].exit_code, 2);
    assert_eq!(
        outputs[19].stderr,
        json_error("USAGE", 2, "flag not allowed: --view")
    );
    assert_eq!(outputs[20].exit_code, 2);
    assert_eq!(
        outputs[20].stderr,
        json_error("USAGE", 2, "invalid value for flag: --view")
    );
    assert_eq!(outputs[21].exit_code, 0);
    assert!(outputs[21].stdout.starts_with("node ready\n"));
    assert_eq!(outputs[22].stdout, nl("flygraph 0.2.0"));
}
