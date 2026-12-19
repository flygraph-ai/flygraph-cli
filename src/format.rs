use flygraph_core::{Change, ClaimRow, EdgeRow, NodeRow, Recorded};

pub const HELP_TEXT: &str = "flygraph-cli\ninit\nstore init|clock\nvocab list|add|retire\nnode record|retire|get|list|unclaimed|history\nedge record|retire|get|list\nclaim acquire|retire|transfer|list|get|history\nevent list\n--db --now --format --help --version";

pub const VERSION_TEXT: &str = "flygraph-cli 0.1.0";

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

pub fn render_nodes(fmt: OutputFormat, rows: &[NodeRow]) -> String {
    let text: Vec<String> = rows.iter().map(render_node_text).collect();
    let json: Vec<String> = rows.iter().map(render_node_json).collect();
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
