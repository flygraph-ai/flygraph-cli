use flygraph_core::{Change, ClaimRow, EdgeRow, NodeRow, Recorded};

use crate::args::HelpTopic;

pub const VERSION_TEXT: &str = "flygraph 0.2.0";

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum NodeView {
    Rows,
    Nodes,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum OutputFormat {
    Text,
    Json,
}

pub fn json_escape(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        push_json_char(&mut out, c);
    }
    out.push('"');
    out
}

fn push_json_char(out: &mut String, c: char) {
    match c {
        '"' => out.push_str("\\\""),
        '\\' => out.push_str("\\\\"),
        '\u{0008}' => out.push_str("\\b"),
        '\u{000c}' => out.push_str("\\f"),
        '\n' => out.push_str("\\n"),
        '\r' => out.push_str("\\r"),
        '\t' => out.push_str("\\t"),
        c if (c as u32) < 32 => push_json_u00(out, c as u32),
        c => out.push(c),
    }
}

fn push_json_u00(out: &mut String, n: u32) {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    out.push_str("\\u00");
    out.push(HEX[(n / 16) as usize] as char);
    out.push(HEX[(n % 16) as usize] as char);
}

pub fn json_opt_string(value: &Option<String>) -> String {
    match value {
        Some(v) => json_escape(v),
        None => "null".to_string(),
    }
}

pub fn json_array(xs: &[String]) -> String {
    let mut out = String::from("[");
    for (i, item) in xs.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        out.push_str(item);
    }
    out.push(']');
    out
}

pub fn join_lines(xs: &[String]) -> String {
    xs.join("\n")
}

pub fn format_lines(fmt: OutputFormat, text: &[String], json: &[String]) -> String {
    match fmt {
        OutputFormat::Text => join_lines(text),
        OutputFormat::Json => json_array(json),
    }
}

pub fn render_write_ok(fmt: OutputFormat, eid: impl std::fmt::Display) -> String {
    match fmt {
        OutputFormat::Text => eid.to_string(),
        OutputFormat::Json => format!("{{\"event_id\":{eid}}}"),
    }
}

pub fn render_claim_write_ok(
    fmt: OutputFormat,
    eid: impl std::fmt::Display,
    claim_id: &str,
) -> String {
    match fmt {
        OutputFormat::Text => format!("{eid} {claim_id}"),
        OutputFormat::Json => {
            format!(
                "{{\"event_id\":{eid},\"claim_id\":{}}}",
                json_escape(claim_id)
            )
        }
    }
}

pub fn terminate(s: String) -> String {
    if s.is_empty() { s } else { s + "\n" }
}

fn error_kind(code: i32) -> &'static str {
    match code {
        2 => "USAGE",
        3 => "NOT_FOUND",
        4 => "CONFLICT",
        5 => "INVARIANT",
        _ => "STORAGE",
    }
}

fn strip_kind_prefix(code: i32, msg: &str) -> &str {
    let prefix = match code {
        2 => "USAGE: ",
        3 => "NOT_FOUND: ",
        4 => "CONFLICT: ",
        5 => "INVARIANT: ",
        _ => "STORAGE: ",
    };
    match msg.strip_prefix(prefix) {
        Some(rest) => rest,
        None => msg,
    }
}

pub fn render_error(fmt: OutputFormat, code: i32, msg: &str) -> String {
    match fmt {
        OutputFormat::Text => msg.to_string(),
        OutputFormat::Json => format!(
            "{{\"code\":{},\"exit_code\":{code},\"message\":{}}}",
            json_escape(error_kind(code)),
            json_escape(strip_kind_prefix(code, msg))
        ),
    }
}

fn exit_help_lines() -> Vec<String> {
    [
        "0 ok",
        "2 usage",
        "3 not found",
        "4 conflict",
        "5 invariant",
        "6 storage",
    ]
    .into_iter()
    .map(str::to_string)
    .collect()
}

fn global_flag_lines() -> Vec<String> {
    [
        "--db <path> default .flygraph/flygraph.db",
        "--now <i64>",
        "--format text|json default json",
        "--help",
        "-h",
        "--version",
        "-V",
        "help",
    ]
    .into_iter()
    .map(str::to_string)
    .collect()
}

fn root_help_lines() -> Vec<String> {
    let mut lines: Vec<String> = [
        "flygraph",
        "init",
        "ready",
        "store init",
        "store clock",
        "vocab list",
        "vocab add <kind>",
        "vocab retire <kind>",
        "node record <node_id> <kind>",
        "node retire <node_id>",
        "node get <node_id>",
        "node list",
        "node unclaimed",
        "node ready",
        "node history <node_id>",
        "edge record <edge_id> <src_node_id> <dst_node_id> <kind>",
        "edge retire <edge_id> <src_node_id> <dst_node_id>",
        "edge get <edge_id>",
        "edge list",
        "claim acquire <node_id> <holder>",
        "claim retire <claim_id>",
        "claim transfer <claim_id> <holder>",
        "claim list",
        "claim get <node_id>",
        "claim history <node_id>",
        "event list",
    ]
    .into_iter()
    .map(str::to_string)
    .collect();
    lines.extend(global_flag_lines());
    lines.extend(exit_help_lines());
    lines
}

fn space_help_lines(space: &str) -> Vec<String> {
    match space {
        "store" => vec!["store", "init", "clock"],
        "vocab" => vec!["vocab", "list", "add <kind>", "retire <kind>"],
        "node" => vec![
            "node",
            "record <node_id> <kind>",
            "retire <node_id>",
            "get <node_id>",
            "list",
            "unclaimed",
            "ready",
            "history <node_id>",
        ],
        "edge" => vec![
            "edge",
            "record <edge_id> <src_node_id> <dst_node_id> <kind>",
            "retire <edge_id> <src_node_id> <dst_node_id>",
            "get <edge_id>",
            "list",
        ],
        "claim" => vec![
            "claim",
            "acquire <node_id> <holder>",
            "retire <claim_id>",
            "transfer <claim_id> <holder>",
            "list",
            "get <node_id>",
            "history <node_id>",
        ],
        "event" => vec!["event", "list"],
        other => vec![other],
    }
    .into_iter()
    .map(str::to_string)
    .collect()
}

fn leaf_usage_line(space: &str, action: &str) -> String {
    match (space, action) {
        ("store", "init") => "store init".to_string(),
        ("store", "clock") => "store clock".to_string(),
        ("vocab", "list") => "vocab list".to_string(),
        ("vocab", "add") => "vocab add <kind>".to_string(),
        ("vocab", "retire") => "vocab retire <kind>".to_string(),
        ("node", "record") => "node record <node_id> <kind>".to_string(),
        ("node", "retire") => "node retire <node_id>".to_string(),
        ("node", "get") => "node get <node_id>".to_string(),
        ("node", "list") => "node list".to_string(),
        ("node", "unclaimed") => "node unclaimed".to_string(),
        ("node", "ready") => "node ready".to_string(),
        ("node", "history") => "node history <node_id>".to_string(),
        ("edge", "record") => {
            "edge record <edge_id> <src_node_id> <dst_node_id> <kind>".to_string()
        }
        ("edge", "retire") => "edge retire <edge_id> <src_node_id> <dst_node_id>".to_string(),
        ("edge", "get") => "edge get <edge_id>".to_string(),
        ("edge", "list") => "edge list".to_string(),
        ("claim", "acquire") => "claim acquire <node_id> <holder>".to_string(),
        ("claim", "retire") => "claim retire <claim_id>".to_string(),
        ("claim", "transfer") => "claim transfer <claim_id> <holder>".to_string(),
        ("claim", "list") => "claim list".to_string(),
        ("claim", "get") => "claim get <node_id>".to_string(),
        ("claim", "history") => "claim history <node_id>".to_string(),
        ("event", "list") => "event list".to_string(),
        _ => format!("{space} {action}"),
    }
}

fn leaf_flag_lines(space: &str, action: &str) -> Vec<String> {
    let flags: &[&str] = match (space, action) {
        ("node", "record") => &["--value <string>"],
        ("node", "get") => &["--view rows|nodes default rows"],
        ("node", "list") | ("node", "unclaimed") => &[
            "--all-of <kind>",
            "--none-of <kind>",
            "--limit <nat> default 4294967295",
            "--view rows|nodes default rows",
        ],
        ("node", "ready") => &[
            "--depends-on <edge_kind>",
            "--done-kind <kind>",
            "--all-of <kind>",
            "--none-of <kind>",
            "--limit <nat> default 4294967295",
            "--view rows|nodes default rows",
        ],
        ("edge", "list") => &["--from <node_id>", "--to <node_id>"],
        ("claim", "acquire") | ("claim", "transfer") => &[
            "--ttl <i64>",
            "--expires-at <i64>",
            "--claim-id <uuid>",
            "exactly one of --ttl <i64> or --expires-at <i64> is required",
        ],
        ("event", "list") => &[
            "--after <nat> default 0",
            "--limit <nat> default 4294967295",
        ],
        _ => &[],
    };
    flags.iter().map(|s| (*s).to_string()).collect()
}

pub fn help_text(topic: &HelpTopic) -> String {
    match topic {
        HelpTopic::Root => join_lines(&root_help_lines()),
        HelpTopic::Space(space) => join_lines(&space_help_lines(space)),
        HelpTopic::Leaf(space, action) => {
            let mut lines = vec![leaf_usage_line(space, action)];
            lines.extend(leaf_flag_lines(space, action));
            lines.extend(global_flag_lines());
            lines.extend(exit_help_lines());
            join_lines(&lines)
        }
    }
}

pub fn render_init_ok(fmt: OutputFormat, path: &str) -> String {
    match fmt {
        OutputFormat::Text => path.to_string(),
        OutputFormat::Json => format!("{{\"path\":{}}}", json_escape(path)),
    }
}

pub fn render_clock(fmt: OutputFormat, last: i64) -> String {
    match fmt {
        OutputFormat::Text => last.to_string(),
        OutputFormat::Json => format!("{{\"last_recorded_at\":{last}}}"),
    }
}

pub fn render_vocab(fmt: OutputFormat, version: i64, kinds: &[String]) -> String {
    match fmt {
        OutputFormat::Text => render_vocab_text(version, kinds),
        OutputFormat::Json => render_vocab_json(version, kinds),
    }
}

fn render_vocab_text(version: i64, kinds: &[String]) -> String {
    let mut lines = vec![version.to_string()];
    lines.extend(kinds.iter().cloned());
    join_lines(&lines)
}

fn render_vocab_json(version: i64, kinds: &[String]) -> String {
    let escaped: Vec<String> = kinds.iter().map(|k| json_escape(k)).collect();
    format!(
        "{{\"version\":{version},\"kinds\":{}}}",
        json_array(&escaped)
    )
}

fn render_value_text(value: &Option<String>) -> &str {
    match value {
        Some(v) => v.as_str(),
        None => "-",
    }
}

pub fn render_node_text(r: &NodeRow) -> String {
    format!(
        "{} {} {} {}",
        r.event_id,
        r.node_id,
        r.kind,
        render_value_text(&r.value)
    )
}

pub fn render_edge_text(r: &EdgeRow) -> String {
    format!(
        "{} {} {} {} {}",
        r.event_id, r.edge_id, r.src_node_id, r.dst_node_id, r.kind
    )
}

pub fn render_claim_text(r: &ClaimRow) -> String {
    format!(
        "{} {} {} {} {} {}",
        r.event_id, r.claim_id, r.node_id, r.holder, r.kind, r.expires_at
    )
}

pub fn render_node_json(r: &NodeRow) -> String {
    format!(
        "{{\"event_id\":{},\"node_id\":{},\"kind\":{},\"value\":{}}}",
        r.event_id,
        json_escape(&r.node_id),
        json_escape(&r.kind),
        json_opt_string(&r.value)
    )
}

pub fn render_edge_json(r: &EdgeRow) -> String {
    format!(
        "{{\"event_id\":{},\"edge_id\":{},\"src_node_id\":{},\"dst_node_id\":{},\"kind\":{}}}",
        r.event_id,
        json_escape(&r.edge_id),
        json_escape(&r.src_node_id),
        json_escape(&r.dst_node_id),
        json_escape(&r.kind)
    )
}

pub fn render_claim_json(r: &ClaimRow) -> String {
    format!(
        "{{\"event_id\":{},\"claim_id\":{},\"node_id\":{},\"holder\":{},\"kind\":{},\"expires_at\":{}}}",
        r.event_id,
        json_escape(&r.claim_id.to_string()),
        json_escape(&r.node_id),
        json_escape(&r.holder),
        json_escape(&r.kind),
        r.expires_at
    )
}

fn render_kind_json(r: &NodeRow) -> String {
    format!(
        "{{\"event_id\":{},\"kind\":{},\"value\":{}}}",
        r.event_id,
        json_escape(&r.kind),
        json_opt_string(&r.value)
    )
}

fn group_node_rows(rows: &[NodeRow]) -> Vec<(String, Vec<NodeRow>)> {
    let mut ids = Vec::new();
    for row in rows {
        if !ids.iter().any(|id| id == &row.node_id) {
            ids.push(row.node_id.clone());
        }
    }
    ids.into_iter()
        .map(|nid| {
            let grouped: Vec<NodeRow> = rows.iter().filter(|r| r.node_id == nid).cloned().collect();
            (nid, grouped)
        })
        .collect()
}

fn render_node_group_json(group: &(String, Vec<NodeRow>)) -> String {
    let kinds: Vec<String> = group.1.iter().map(render_kind_json).collect();
    format!(
        "{{\"node_id\":{},\"kinds\":{}}}",
        json_escape(&group.0),
        json_array(&kinds)
    )
}

pub fn render_nodes(fmt: OutputFormat, view: NodeView, rows: &[NodeRow]) -> String {
    let text: Vec<String> = rows.iter().map(render_node_text).collect();
    let json: Vec<String> = match (fmt, view) {
        (OutputFormat::Json, NodeView::Nodes) => group_node_rows(rows)
            .iter()
            .map(render_node_group_json)
            .collect(),
        _ => rows.iter().map(render_node_json).collect(),
    };
    format_lines(fmt, &text, &json)
}

pub fn render_edges(fmt: OutputFormat, rows: &[EdgeRow]) -> String {
    let text: Vec<String> = rows.iter().map(render_edge_text).collect();
    let json: Vec<String> = rows.iter().map(render_edge_json).collect();
    format_lines(fmt, &text, &json)
}

pub fn render_claims(fmt: OutputFormat, rows: &[ClaimRow]) -> String {
    let text: Vec<String> = rows.iter().map(render_claim_text).collect();
    let json: Vec<String> = rows.iter().map(render_claim_json).collect();
    format_lines(fmt, &text, &json)
}

pub fn render_edge_get(fmt: OutputFormat, row: Option<&EdgeRow>) -> String {
    match (row, fmt) {
        (Some(r), OutputFormat::Text) => render_edge_text(r),
        (None, OutputFormat::Text) => String::new(),
        (Some(r), OutputFormat::Json) => render_edge_json(r),
        (None, OutputFormat::Json) => "null".to_string(),
    }
}

pub fn render_claim_get(fmt: OutputFormat, row: Option<&ClaimRow>) -> String {
    match (row, fmt) {
        (Some(r), OutputFormat::Text) => render_claim_text(r),
        (None, OutputFormat::Text) => String::new(),
        (Some(r), OutputFormat::Json) => render_claim_json(r),
        (None, OutputFormat::Json) => "null".to_string(),
    }
}

pub fn render_node_history(fmt: OutputFormat, rows: &[Recorded<NodeRow>]) -> String {
    let text: Vec<String> = rows
        .iter()
        .map(|p| format!("{} {}", p.recorded_at, render_node_text(&p.row)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|p| {
            format!(
                "{{\"recorded_at\":{},\"row\":{}}}",
                p.recorded_at,
                render_node_json(&p.row)
            )
        })
        .collect();
    format_lines(fmt, &text, &json)
}

pub fn render_claim_history(fmt: OutputFormat, rows: &[Recorded<ClaimRow>]) -> String {
    let text: Vec<String> = rows
        .iter()
        .map(|p| format!("{} {}", p.recorded_at, render_claim_text(&p.row)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|p| {
            format!(
                "{{\"recorded_at\":{},\"row\":{}}}",
                p.recorded_at,
                render_claim_json(&p.row)
            )
        })
        .collect();
    format_lines(fmt, &text, &json)
}

pub fn render_events(fmt: OutputFormat, rows: &[Recorded<Change>]) -> String {
    let text: Vec<String> = rows
        .iter()
        .map(|p| format!("{} {}", p.recorded_at, render_change_text(&p.row)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|p| {
            format!(
                "{{\"recorded_at\":{},\"change\":{}}}",
                p.recorded_at,
                render_change_json(&p.row)
            )
        })
        .collect();
    format_lines(fmt, &text, &json)
}

fn vocab_action(retired: bool) -> &'static str {
    if retired { "retire" } else { "add" }
}

pub fn render_change_text(change: &Change) -> String {
    match change {
        Change::Kind(r) => format!(
            "vocab {} {} {} {}",
            r.event_id,
            r.kind,
            vocab_action(r.retired),
            r.version
        ),
        Change::Node(r) => format!("node {}", render_node_text(r)),
        Change::Edge(r) => format!("edge {}", render_edge_text(r)),
        Change::Claim(r) => format!("claim {}", render_claim_text(r)),
        _ => String::new(),
    }
}

pub fn render_change_json(change: &Change) -> String {
    match change {
        Change::Kind(r) => render_kind_change_json(r),
        Change::Node(r) => render_node_change_json(r),
        Change::Edge(r) => render_edge_change_json(r),
        Change::Claim(r) => render_claim_change_json(r),
        _ => "null".to_string(),
    }
}

fn render_kind_change_json(r: &flygraph_core::KindRow) -> String {
    format!(
        "{{\"type\":\"vocab\",\"event_id\":{},\"kind\":{},\"action\":{},\"version\":{}}}",
        r.event_id,
        json_escape(&r.kind),
        json_escape(vocab_action(r.retired)),
        r.version
    )
}

fn render_node_change_json(r: &NodeRow) -> String {
    format!(
        "{{\"type\":\"node\",\"event_id\":{},\"node_id\":{},\"kind\":{},\"value\":{}}}",
        r.event_id,
        json_escape(&r.node_id),
        json_escape(&r.kind),
        json_opt_string(&r.value)
    )
}

fn render_edge_change_json(r: &EdgeRow) -> String {
    format!(
        "{{\"type\":\"edge\",\"event_id\":{},\"edge_id\":{},\"src_node_id\":{},\"dst_node_id\":{},\"kind\":{}}}",
        r.event_id,
        json_escape(&r.edge_id),
        json_escape(&r.src_node_id),
        json_escape(&r.dst_node_id),
        json_escape(&r.kind)
    )
}

fn render_claim_change_json(r: &ClaimRow) -> String {
    format!(
        "{{\"type\":\"claim\",\"event_id\":{},\"claim_id\":{},\"node_id\":{},\"holder\":{},\"kind\":{},\"expires_at\":{}}}",
        r.event_id,
        json_escape(&r.claim_id.to_string()),
        json_escape(&r.node_id),
        json_escape(&r.holder),
        json_escape(&r.kind),
        r.expires_at
    )
}
