use crate::format::{NodeView, OutputFormat};

pub const DEFAULT_DB_PATH: &str = ".flygraph/flygraph.db";
pub const DEFAULT_LIMIT: u64 = 4294967295;
pub const USAGE_INVALID: &str = "USAGE: invalid arguments";
pub const USAGE_OVERFLOW: &str = "USAGE: now + ttl overflow";
pub const MISSING_DB: &str = "NOT_FOUND: database does not exist";

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct UtilityFlags {
    pub db: Option<String>,
    pub now: Option<i64>,
    pub format: OutputFormat,
    pub view: NodeView,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum EdgeDir {
    All,
    FromNode(String),
    ToNode(String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum ExpirySpec {
    ExpiresAt(i64),
    Ttl(i64),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum CliCmd {
    StoreInit(UtilityFlags),
    StoreClock(UtilityFlags),
    VocabList(UtilityFlags),
    VocabAdd(String, UtilityFlags),
    VocabRetire(String, UtilityFlags),
    NodeRecord(String, String, Option<String>, UtilityFlags),
    NodeRetire(String, UtilityFlags),
    NodeGet(String, UtilityFlags),
    NodeList(Vec<String>, Vec<String>, u64, UtilityFlags),
    NodeUnclaimed(Vec<String>, Vec<String>, u64, UtilityFlags),
    NodeReady(
        Vec<String>,
        Vec<String>,
        Vec<String>,
        Vec<String>,
        u64,
        UtilityFlags,
    ),
    NodeHistory(String, UtilityFlags),
    EdgeRecord(String, String, String, String, UtilityFlags),
    EdgeRetire(String, String, String, UtilityFlags),
    EdgeGet(String, UtilityFlags),
    EdgeList(EdgeDir, UtilityFlags),
    ClaimAcquire(String, String, ExpirySpec, Option<String>, UtilityFlags),
    ClaimRetire(String, UtilityFlags),
    ClaimTransfer(String, String, ExpirySpec, Option<String>, UtilityFlags),
    ClaimList(UtilityFlags),
    ClaimGet(String, UtilityFlags),
    ClaimHistory(String, UtilityFlags),
    EventList(u64, u64, UtilityFlags),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum HelpTopic {
    Root,
    Space(String),
    Leaf(String, String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum Parsed {
    Help(HelpTopic),
    Version,
    Command(CliCmd),
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct RawFlags {
    db: Option<String>,
    now: Option<i64>,
    format: Option<OutputFormat>,
    value: Option<String>,
    all_of: Vec<String>,
    none_of: Vec<String>,
    limit: Option<u64>,
    from_node: Option<String>,
    to_node: Option<String>,
    expires_at: Option<i64>,
    ttl: Option<i64>,
    claim_id: Option<String>,
    after: Option<u64>,
    view: Option<NodeView>,
    depends_on: Vec<String>,
    done_kind: Vec<String>,
}

impl RawFlags {
    fn empty() -> Self {
        Self {
            db: None,
            now: None,
            format: None,
            value: None,
            all_of: Vec::new(),
            none_of: Vec::new(),
            limit: None,
            from_node: None,
            to_node: None,
            expires_at: None,
            ttl: None,
            claim_id: None,
            after: None,
            view: None,
            depends_on: Vec::new(),
            done_kind: Vec::new(),
        }
    }
}

impl CliCmd {
    pub fn utility(&self) -> &UtilityFlags {
        match self {
            Self::StoreInit(u) | Self::StoreClock(u) | Self::VocabList(u) | Self::ClaimList(u) => u,
            Self::VocabAdd(_, u)
            | Self::VocabRetire(_, u)
            | Self::NodeRetire(_, u)
            | Self::NodeGet(_, u)
            | Self::NodeHistory(_, u)
            | Self::EdgeGet(_, u)
            | Self::ClaimRetire(_, u)
            | Self::ClaimGet(_, u)
            | Self::ClaimHistory(_, u) => u,
            Self::NodeRecord(_, _, _, u)
            | Self::NodeList(_, _, _, u)
            | Self::NodeUnclaimed(_, _, _, u)
            | Self::NodeReady(_, _, _, _, _, u)
            | Self::EdgeRetire(_, _, _, u)
            | Self::EventList(_, _, u) => u,
            Self::EdgeRecord(_, _, _, _, u)
            | Self::ClaimAcquire(_, _, _, _, u)
            | Self::ClaimTransfer(_, _, _, _, u) => u,
            Self::EdgeList(_, u) => u,
        }
    }

    pub fn is_store_init(&self) -> bool {
        matches!(self, Self::StoreInit(_))
    }
}

fn is_help_space(space: &str) -> bool {
    matches!(
        space,
        "store" | "vocab" | "node" | "edge" | "claim" | "event"
    )
}

fn is_help_leaf(space: &str, action: &str) -> bool {
    matches!(
        (space, action),
        ("store", "init")
            | ("store", "clock")
            | ("vocab", "list")
            | ("vocab", "add")
            | ("vocab", "retire")
            | ("node", "record")
            | ("node", "retire")
            | ("node", "get")
            | ("node", "list")
            | ("node", "unclaimed")
            | ("node", "ready")
            | ("node", "history")
            | ("edge", "record")
            | ("edge", "retire")
            | ("edge", "get")
            | ("edge", "list")
            | ("claim", "acquire")
            | ("claim", "retire")
            | ("claim", "transfer")
            | ("claim", "list")
            | ("claim", "get")
            | ("claim", "history")
            | ("event", "list")
    )
}

fn help_topic_of(pos: &[String]) -> Option<HelpTopic> {
    match pos {
        [] => Some(HelpTopic::Root),
        [init] if init == "init" => Some(HelpTopic::Leaf("store".to_string(), "init".to_string())),
        [ready] if ready == "ready" => {
            Some(HelpTopic::Leaf("node".to_string(), "ready".to_string()))
        }
        [space] if is_help_space(space) => Some(HelpTopic::Space(space.clone())),
        [space, action] if is_help_leaf(space, action) => {
            Some(HelpTopic::Leaf(space.clone(), action.clone()))
        }
        _ => None,
    }
}

fn help_walk(argv: &[String]) -> Option<(usize, Vec<String>, RawFlags)> {
    let mut n = 0;
    let mut pos = Vec::new();
    let mut raw = RawFlags::empty();
    let mut i = 0;
    while i < argv.len() {
        let t = &argv[i];
        if is_help_flag(t) {
            n += 1;
            i += 1;
            continue;
        }
        if is_version_flag(t) {
            return None;
        }
        let (name, eqv) = split_eq_flag(t);
        if is_global_name(&name) {
            i = apply_help_global(argv, i, &name, eqv, &mut raw)?;
            continue;
        }
        if is_flag(t) {
            return None;
        }
        pos.push(t.clone());
        i += 1;
    }
    Some((n, pos, raw))
}

fn apply_help_global(
    argv: &[String],
    i: usize,
    name: &str,
    eqv: Option<String>,
    raw: &mut RawFlags,
) -> Option<usize> {
    match eqv {
        Some(value) => {
            apply_named_flag(name, &value, raw)?;
            Some(i + 1)
        }
        None => {
            let value = argv.get(i + 1)?;
            apply_named_flag(name, value, raw)?;
            Some(i + 2)
        }
    }
}

fn drop_help_command(pos: &[String]) -> Vec<String> {
    match pos {
        [help, rest @ ..] if help == "help" => rest.to_vec(),
        _ => pos.to_vec(),
    }
}

fn parse_help(argv: &[String]) -> Option<HelpTopic> {
    let (n, pos, _) = help_walk(argv)?;
    if n > 1 {
        return None;
    }
    if n == 1 {
        return help_topic_of(&pos);
    }
    match pos.first().map(String::as_str) {
        Some("help") => help_topic_of(&drop_help_command(&pos)),
        _ => None,
    }
}

pub fn requested_format(argv: &[String]) -> OutputFormat {
    requested_format_go(OutputFormat::Json, argv)
}

fn requested_format_go(fmt: OutputFormat, argv: &[String]) -> OutputFormat {
    let mut fmt = fmt;
    let mut i = 0;
    while i < argv.len() {
        let (next_fmt, next_i) = scan_format_at(argv, i, fmt);
        fmt = next_fmt;
        i = next_i;
    }
    fmt
}

fn scan_format_at(argv: &[String], i: usize, fmt: OutputFormat) -> (OutputFormat, usize) {
    let Some(tok) = argv.get(i) else {
        return (fmt, i + 1);
    };
    let (name, eqv) = split_eq_flag(tok);
    if name == "--format" {
        return scan_format_value(argv, i, eqv, fmt);
    }
    if eqv.is_some() {
        return (fmt, i + 1);
    }
    if is_known_flag(&name) {
        if argv.get(i + 1).is_some() {
            (fmt, i + 2)
        } else {
            (fmt, argv.len())
        }
    } else {
        (fmt, i + 1)
    }
}

fn scan_format_value(
    argv: &[String],
    i: usize,
    eqv: Option<String>,
    fmt: OutputFormat,
) -> (OutputFormat, usize) {
    match eqv.as_deref() {
        Some("text") => (OutputFormat::Text, i + 1),
        Some("json") => (OutputFormat::Json, i + 1),
        Some(_) => (fmt, i + 1),
        None => match argv.get(i + 1).map(String::as_str) {
            Some("text") => (OutputFormat::Text, i + 2),
            Some("json") => (OutputFormat::Json, i + 2),
            _ => (fmt, i + 1),
        },
    }
}

pub fn parse_args(argv: &[String]) -> Result<Parsed, UsageReason> {
    match parse_args_ok(argv) {
        Some(parsed) => Ok(parsed),
        None => Err(diagnose_usage(argv)),
    }
}

fn parse_args_ok(argv: &[String]) -> Option<Parsed> {
    if let Some(topic) = parse_help(argv) {
        return Some(Parsed::Help(topic));
    }
    if argv == ["--version"] || argv == ["-V"] {
        return Some(Parsed::Version);
    }
    parse_main(argv)
}

fn parse_main(argv: &[String]) -> Option<Parsed> {
    let (lead, rest) = take_global_tokens(argv);
    let raw0 = parse_flag_list(&lead)?;
    match rest.as_slice() {
        [init, more @ ..] if init == "init" => {
            let (pos, flags) = take_positionals(more);
            parse_store("init", &pos, &flags, raw0).map(Parsed::Command)
        }
        [ready, more @ ..] if ready == "ready" => {
            let (pos, flags) = take_positionals(more);
            parse_node("ready", &pos, &flags, raw0).map(Parsed::Command)
        }
        [space, action, more @ ..] => parse_command(space, action, more, raw0).map(Parsed::Command),
        _ => None,
    }
}

fn parse_command(space: &str, action: &str, rest: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let (pos, flags) = take_positionals(rest);
    parsed_for(space, action, &pos, &flags, raw0)
}

fn parsed_for(
    space: &str,
    action: &str,
    pos: &[String],
    flags: &[String],
    raw0: RawFlags,
) -> Option<CliCmd> {
    match space {
        "store" => parse_store(action, pos, flags, raw0),
        "vocab" => parse_vocab(action, pos, flags, raw0),
        "node" => parse_node(action, pos, flags, raw0),
        "edge" => parse_edge(action, pos, flags, raw0),
        "claim" => parse_claim(action, pos, flags, raw0),
        "event" => parse_event(action, pos, flags, raw0),
        _ => None,
    }
}

fn parse_store(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    if !no_command_flags(&raw) {
        return None;
    }
    let u = utility_of(&raw);
    match (action, pos) {
        ("init", []) => Some(CliCmd::StoreInit(u)),
        ("clock", []) => Some(CliCmd::StoreClock(u)),
        _ => None,
    }
}

fn parse_vocab(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    if !no_command_flags(&raw) {
        return None;
    }
    let u = utility_of(&raw);
    match (action, pos) {
        ("list", []) => Some(CliCmd::VocabList(u)),
        ("add", [k]) => Some(CliCmd::VocabAdd(k.clone(), u)),
        ("retire", [k]) => Some(CliCmd::VocabRetire(k.clone(), u)),
        _ => None,
    }
}

fn parse_node(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    let u = utility_of(&raw);
    match action {
        "record" => parse_node_record(pos, &raw, u),
        "retire" => parse_node_one(pos, &raw, u, CliCmd::NodeRetire),
        "get" => parse_node_get(pos, &raw, u),
        "list" => parse_node_list(pos, &raw, u, false),
        "unclaimed" => parse_node_list(pos, &raw, u, true),
        "ready" => parse_node_ready(pos, &raw, u),
        "history" => parse_node_one(pos, &raw, u, CliCmd::NodeHistory),
        _ => None,
    }
}

fn parse_node_record(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [nid, kind] = pos else {
        return None;
    };
    if !node_record_flags_ok(raw) {
        return None;
    }
    Some(CliCmd::NodeRecord(
        nid.clone(),
        kind.clone(),
        raw.value.clone(),
        u,
    ))
}

fn node_record_flags_ok(raw: &RawFlags) -> bool {
    raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
        && no_extra_flags(raw)
}

fn parse_node_get(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [nid] = pos else {
        return None;
    };
    if !no_view_command_flags(raw) {
        return None;
    }
    Some(CliCmd::NodeGet(nid.clone(), u))
}

fn parse_node_ready(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !node_ready_flags_ok(raw) {
        return None;
    }
    Some(CliCmd::NodeReady(
        raw.all_of.clone(),
        raw.none_of.clone(),
        raw.depends_on.clone(),
        raw.done_kind.clone(),
        raw.limit.unwrap_or(DEFAULT_LIMIT),
        u,
    ))
}

fn parse_node_one(
    pos: &[String],
    raw: &RawFlags,
    u: UtilityFlags,
    ctor: fn(String, UtilityFlags) -> CliCmd,
) -> Option<CliCmd> {
    let [nid] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(ctor(nid.clone(), u))
}

fn parse_node_list(
    pos: &[String],
    raw: &RawFlags,
    u: UtilityFlags,
    unclaimed: bool,
) -> Option<CliCmd> {
    if !pos.is_empty() || !node_list_flags_ok(raw) {
        return None;
    }
    let limit = raw.limit.unwrap_or(DEFAULT_LIMIT);
    if unclaimed {
        Some(CliCmd::NodeUnclaimed(
            raw.all_of.clone(),
            raw.none_of.clone(),
            limit,
            u,
        ))
    } else {
        Some(CliCmd::NodeList(
            raw.all_of.clone(),
            raw.none_of.clone(),
            limit,
            u,
        ))
    }
}

fn node_list_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
        && raw.depends_on.is_empty()
        && raw.done_kind.is_empty()
}

fn node_ready_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
}

fn parse_edge(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    let u = utility_of(&raw);
    match action {
        "record" => parse_edge_record(pos, &raw, u),
        "retire" => parse_edge_retire(pos, &raw, u),
        "get" => parse_edge_get(pos, &raw, u),
        "list" => parse_edge_list(pos, &raw, u),
        _ => None,
    }
}

fn parse_edge_record(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [eid, src, dst, kind] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeRecord(
        eid.clone(),
        src.clone(),
        dst.clone(),
        kind.clone(),
        u,
    ))
}

fn parse_edge_retire(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [eid, src, dst] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeRetire(eid.clone(), src.clone(), dst.clone(), u))
}

fn parse_edge_get(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [eid] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeGet(eid.clone(), u))
}

fn parse_edge_list(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !edge_list_flags_ok(raw) {
        return None;
    }
    match (&raw.from_node, &raw.to_node) {
        (None, None) => Some(CliCmd::EdgeList(EdgeDir::All, u)),
        (Some(nid), None) => Some(CliCmd::EdgeList(EdgeDir::FromNode(nid.clone()), u)),
        (None, Some(nid)) => Some(CliCmd::EdgeList(EdgeDir::ToNode(nid.clone()), u)),
        (Some(_), Some(_)) => None,
    }
}

fn edge_list_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
        && no_extra_flags(raw)
}

fn parse_claim(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    let u = utility_of(&raw);
    match action {
        "acquire" => parse_claim_acquire(pos, &raw, u),
        "retire" => parse_claim_retire(pos, &raw, u),
        "transfer" => parse_claim_transfer(pos, &raw, u),
        "list" => parse_claim_list(pos, &raw, u),
        "get" => parse_node_one(pos, &raw, u, CliCmd::ClaimGet),
        "history" => parse_node_one(pos, &raw, u, CliCmd::ClaimHistory),
        _ => None,
    }
}

fn parse_claim_acquire(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [nid, holder] = pos else {
        return None;
    };
    if !claim_expiry_flags_ok(raw) {
        return None;
    }
    let exp = expiry_of(raw)?;
    Some(CliCmd::ClaimAcquire(
        nid.clone(),
        holder.clone(),
        exp,
        raw.claim_id.clone(),
        u,
    ))
}

fn parse_claim_retire(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [cid] = pos else {
        return None;
    };
    if !is_uuid(cid) || !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::ClaimRetire(normalize_uuid(cid), u))
}

fn parse_claim_transfer(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    let [old, holder] = pos else {
        return None;
    };
    if !is_uuid(old) || !claim_expiry_flags_ok(raw) {
        return None;
    }
    let exp = expiry_of(raw)?;
    Some(CliCmd::ClaimTransfer(
        normalize_uuid(old),
        holder.clone(),
        exp,
        raw.claim_id.clone(),
        u,
    ))
}

fn claim_expiry_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.after.is_none()
        && no_extra_flags(raw)
}

fn parse_claim_list(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::ClaimList(u))
}

fn parse_event(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    if action != "list" || !pos.is_empty() || !event_list_flags_ok(&raw) {
        return None;
    }
    Some(CliCmd::EventList(
        raw.after.unwrap_or(0),
        raw.limit.unwrap_or(DEFAULT_LIMIT),
        utility_of(&raw),
    ))
}

fn event_list_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && no_extra_flags(raw)
}

fn parse_flag_list(flags: &[String]) -> Option<RawFlags> {
    parse_flag_list_from(flags, RawFlags::empty())
}

fn parse_flag_list_from(flags: &[String], mut raw: RawFlags) -> Option<RawFlags> {
    let mut i = 0;
    while i < flags.len() {
        i = apply_flag_at(flags, i, &mut raw)?;
    }
    Some(raw)
}

fn apply_flag_at(flags: &[String], i: usize, raw: &mut RawFlags) -> Option<usize> {
    let flag = flags.get(i)?;
    let (name, eqv) = split_eq_flag(flag);
    match eqv {
        Some(value) => {
            apply_named_flag(&name, &value, raw)?;
            Some(i + 1)
        }
        None => {
            let value = flags.get(i + 1)?;
            apply_named_flag(&name, value, raw)?;
            Some(i + 2)
        }
    }
}

fn take_global_tokens(argv: &[String]) -> (Vec<String>, Vec<String>) {
    let mut lead = Vec::new();
    let mut i = 0;
    while i < argv.len() {
        let (name, eqv) = split_eq_flag(&argv[i]);
        if !is_global_name(&name) {
            break;
        }
        lead.push(argv[i].clone());
        if eqv.is_some() {
            i += 1;
        } else if i + 1 < argv.len() {
            lead.push(argv[i + 1].clone());
            i += 2;
        } else {
            i += 1;
        }
    }
    (lead, argv[i..].to_vec())
}

fn apply_named_flag(flag: &str, value: &str, raw: &mut RawFlags) -> Option<()> {
    if apply_utility_flag(flag, value, raw)? {
        return Some(());
    }
    if apply_node_flag(flag, value, raw)? {
        return Some(());
    }
    if apply_claim_flag(flag, value, raw)? {
        return Some(());
    }
    None
}

fn apply_utility_flag(flag: &str, value: &str, raw: &mut RawFlags) -> Option<bool> {
    match flag {
        "--db" => {
            set_db(value, raw)?;
            Some(true)
        }
        "--now" => {
            set_now(value, raw)?;
            Some(true)
        }
        "--format" => {
            set_format(value, raw)?;
            Some(true)
        }
        _ => Some(false),
    }
}

fn apply_node_flag(flag: &str, value: &str, raw: &mut RawFlags) -> Option<bool> {
    match flag {
        "--value" => {
            set_value(value, raw)?;
            Some(true)
        }
        "--all-of" => {
            push_kind(value, &mut raw.all_of)?;
            Some(true)
        }
        "--none-of" => {
            push_kind(value, &mut raw.none_of)?;
            Some(true)
        }
        "--limit" => {
            set_limit(value, raw)?;
            Some(true)
        }
        "--from" => {
            set_from(value, raw)?;
            Some(true)
        }
        "--to" => {
            set_to(value, raw)?;
            Some(true)
        }
        "--view" => {
            set_view(value, raw)?;
            Some(true)
        }
        "--depends-on" => {
            push_kind(value, &mut raw.depends_on)?;
            Some(true)
        }
        "--done-kind" => {
            push_kind(value, &mut raw.done_kind)?;
            Some(true)
        }
        _ => Some(false),
    }
}

fn apply_claim_flag(flag: &str, value: &str, raw: &mut RawFlags) -> Option<bool> {
    match flag {
        "--expires-at" => {
            set_expires_at(value, raw)?;
            Some(true)
        }
        "--ttl" => {
            set_ttl(value, raw)?;
            Some(true)
        }
        "--claim-id" => {
            set_claim_id(value, raw)?;
            Some(true)
        }
        "--after" => {
            set_after(value, raw)?;
            Some(true)
        }
        _ => Some(false),
    }
}

fn set_db(value: &str, raw: &mut RawFlags) -> Option<()> {
    if value.is_empty() || is_flag(value) {
        return None;
    }
    raw.db = set_once(&raw.db, value.to_string())?;
    Some(())
}

fn set_now(value: &str, raw: &mut RawFlags) -> Option<()> {
    let t = parse_lean_i64(value)?;
    set_once(&raw.now, 0)?;
    raw.now = Some(t);
    Some(())
}

fn set_format(value: &str, raw: &mut RawFlags) -> Option<()> {
    let fmt = parse_format(value)?;
    raw.format = set_once(&raw.format, fmt)?;
    Some(())
}

fn set_value(value: &str, raw: &mut RawFlags) -> Option<()> {
    raw.value = set_once(&raw.value, value.to_string())?;
    Some(())
}

fn push_kind(value: &str, dest: &mut Vec<String>) -> Option<()> {
    if is_flag(value) {
        return None;
    }
    dest.push(value.to_string());
    Some(())
}

fn set_limit(value: &str, raw: &mut RawFlags) -> Option<()> {
    let n = parse_nat_limit(value)?;
    raw.limit = set_once(&raw.limit, n)?;
    Some(())
}

fn set_from(value: &str, raw: &mut RawFlags) -> Option<()> {
    if is_flag(value) {
        return None;
    }
    raw.from_node = set_once(&raw.from_node, value.to_string())?;
    Some(())
}

fn set_to(value: &str, raw: &mut RawFlags) -> Option<()> {
    if is_flag(value) {
        return None;
    }
    raw.to_node = set_once(&raw.to_node, value.to_string())?;
    Some(())
}

fn set_expires_at(value: &str, raw: &mut RawFlags) -> Option<()> {
    let t = parse_lean_i64(value)?;
    raw.expires_at = set_once(&raw.expires_at, t)?;
    Some(())
}

fn set_ttl(value: &str, raw: &mut RawFlags) -> Option<()> {
    let t = parse_lean_i64(value)?;
    raw.ttl = set_once(&raw.ttl, t)?;
    Some(())
}

fn set_claim_id(value: &str, raw: &mut RawFlags) -> Option<()> {
    if !is_uuid(value) {
        return None;
    }
    raw.claim_id = set_once(&raw.claim_id, normalize_uuid(value))?;
    Some(())
}

fn set_after(value: &str, raw: &mut RawFlags) -> Option<()> {
    let n = parse_event_id(value)?;
    raw.after = set_once(&raw.after, n)?;
    Some(())
}

fn parse_format(s: &str) -> Option<OutputFormat> {
    if s == "text" {
        Some(OutputFormat::Text)
    } else if s == "json" {
        Some(OutputFormat::Json)
    } else {
        None
    }
}

fn parse_view(s: &str) -> Option<NodeView> {
    if s == "rows" {
        Some(NodeView::Rows)
    } else if s == "nodes" {
        Some(NodeView::Nodes)
    } else {
        None
    }
}

fn set_view(value: &str, raw: &mut RawFlags) -> Option<()> {
    let view = parse_view(value)?;
    raw.view = set_once(&raw.view, view)?;
    Some(())
}

fn set_once<T: Clone>(cur: &Option<T>, v: T) -> Option<Option<T>> {
    match cur {
        None => Some(Some(v)),
        Some(_) => None,
    }
}

fn utility_of(raw: &RawFlags) -> UtilityFlags {
    UtilityFlags {
        db: raw.db.clone(),
        now: raw.now,
        format: raw.format.unwrap_or(OutputFormat::Json),
        view: raw.view.unwrap_or(NodeView::Rows),
    }
}

fn no_extra_flags(raw: &RawFlags) -> bool {
    raw.view.is_none() && raw.depends_on.is_empty() && raw.done_kind.is_empty()
}

fn no_view_command_flags(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && no_edge_claim_event_flags(raw)
        && raw.depends_on.is_empty()
        && raw.done_kind.is_empty()
}

fn no_command_flags(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && no_edge_claim_event_flags(raw)
        && no_extra_flags(raw)
}

fn no_edge_claim_event_flags(raw: &RawFlags) -> bool {
    raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
}

fn expiry_of(raw: &RawFlags) -> Option<ExpirySpec> {
    match (raw.expires_at, raw.ttl) {
        (Some(t), None) => Some(ExpirySpec::ExpiresAt(t)),
        (None, Some(d)) => Some(ExpirySpec::Ttl(d)),
        _ => None,
    }
}

fn take_positionals(args: &[String]) -> (Vec<String>, Vec<String>) {
    let mut pos = Vec::new();
    for (i, arg) in args.iter().enumerate() {
        if is_flag(arg) {
            return (pos, args[i..].to_vec());
        }
        pos.push(arg.clone());
    }
    (pos, Vec::new())
}

fn is_flag(s: &str) -> bool {
    s.starts_with("--")
}

fn is_help_flag(s: &str) -> bool {
    s == "--help" || s == "-h"
}

fn is_version_flag(s: &str) -> bool {
    s == "--version" || s == "-V"
}

fn split_eq_flag(tok: &str) -> (String, Option<String>) {
    if !tok.starts_with("--") {
        return (tok.to_string(), None);
    }
    match tok.split_once('=') {
        Some((name, value)) => (name.to_string(), Some(value.to_string())),
        None => (tok.to_string(), None),
    }
}

fn is_global_name(name: &str) -> bool {
    name == "--db" || name == "--now" || name == "--format"
}

fn is_known_flag(name: &str) -> bool {
    is_global_name(name)
        || name == "--value"
        || name == "--all-of"
        || name == "--none-of"
        || name == "--limit"
        || name == "--from"
        || name == "--to"
        || name == "--expires-at"
        || name == "--ttl"
        || name == "--claim-id"
        || name == "--after"
        || name == "--view"
        || name == "--depends-on"
        || name == "--done-kind"
}

pub fn is_uuid(s: &str) -> bool {
    let cs: Vec<char> = s.chars().collect();
    cs.len() == 36
        && uuid_hex_range(&cs, 0, 8)
        && cs.get(8) == Some(&'-')
        && uuid_hex_range(&cs, 9, 13)
        && cs.get(13) == Some(&'-')
        && uuid_hex_range(&cs, 14, 18)
        && cs.get(18) == Some(&'-')
        && uuid_hex_range(&cs, 19, 23)
        && cs.get(23) == Some(&'-')
        && uuid_hex_range(&cs, 24, 36)
}

fn uuid_hex_range(cs: &[char], start: usize, end: usize) -> bool {
    cs.get(start..end)
        .map(|slice| slice.iter().copied().all(is_hex_char))
        .unwrap_or(false)
}

fn is_hex_char(c: char) -> bool {
    c.is_ascii_hexdigit()
}

pub fn normalize_uuid(s: &str) -> String {
    s.chars().map(lower_hex_char).collect()
}

fn lower_hex_char(c: char) -> char {
    if ('A'..='F').contains(&c) {
        ((c as u8) + 32) as char
    } else {
        c
    }
}

pub fn parse_lean_i64(s: &str) -> Option<i64> {
    let n = lean_to_int(s)?;
    i64::try_from(n).ok()
}

fn lean_to_int(s: &str) -> Option<i128> {
    if let Some(rest) = s.strip_prefix('-') {
        let mag = i128::try_from(lean_to_nat(rest)?).ok()?;
        Some(-mag)
    } else {
        i128::try_from(lean_to_nat(s)?).ok()
    }
}

fn lean_to_nat(s: &str) -> Option<u128> {
    if !lean_is_nat(s) {
        return None;
    }
    let mut n: u128 = 0;
    for c in s.chars() {
        n = fold_nat_digit(n, c)?;
    }
    Some(n)
}

fn lean_is_nat(s: &str) -> bool {
    let mut last_was_digit = false;
    for c in s.chars() {
        if !lean_nat_char(c, &mut last_was_digit) {
            return false;
        }
    }
    last_was_digit
}

fn lean_nat_char(c: char, last_was_digit: &mut bool) -> bool {
    if c == '_' {
        if !*last_was_digit {
            return false;
        }
        *last_was_digit = false;
        return true;
    }
    if c.is_ascii_digit() {
        *last_was_digit = true;
        return true;
    }
    false
}

fn fold_nat_digit(n: u128, c: char) -> Option<u128> {
    if c == '_' {
        return Some(n);
    }
    let digit = u128::from(c as u8 - b'0');
    n.checked_mul(10)?.checked_add(digit)
}

fn parse_nat(s: &str) -> Option<u64> {
    let n = parse_lean_i64(s)?;
    if n >= 0 { Some(n as u64) } else { None }
}

fn parse_nat_limit(s: &str) -> Option<u64> {
    let n = parse_nat(s)?;
    if n <= DEFAULT_LIMIT { Some(n) } else { None }
}

fn parse_event_id(s: &str) -> Option<u64> {
    parse_nat(s)
}

pub fn resolve_target(flag_db: Option<&str>, env_db: Option<&str>) -> String {
    if let Some(path) = flag_db {
        return path.to_string();
    }
    if let Some(path) = env_db {
        return path.to_string();
    }
    DEFAULT_DB_PATH.to_string()
}

pub fn resolve_now(flag_now: Option<i64>, sys_clock: i64) -> i64 {
    flag_now.unwrap_or(sys_clock)
}

pub fn resolve_expiry(now: i64, spec: &ExpirySpec) -> Option<i64> {
    match spec {
        ExpirySpec::ExpiresAt(t) => Some(*t),
        ExpirySpec::Ttl(d) => now.checked_add(*d),
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum UsageReason {
    MissingCommand,
    UnknownCommand(String),
    UnknownFlag(String),
    DuplicateFlag(String),
    MissingValue(String),
    InvalidValue(String),
    FlagNotAllowed(String),
    MissingExpiry,
    ExclusiveExpiry,
    ExclusiveFromTo,
    MissingArgument(String),
    UnexpectedArgument(String),
    InvalidArgument(String),
}

pub fn usage_message(reason: &UsageReason) -> String {
    match reason {
        UsageReason::MissingCommand => "missing command".to_string(),
        UsageReason::UnknownCommand(name) => format!("unknown command: {name}"),
        UsageReason::UnknownFlag(flag) => format!("unknown flag: {flag}"),
        UsageReason::DuplicateFlag(flag) => format!("duplicate flag: {flag}"),
        UsageReason::MissingValue(flag) => format!("missing value for flag: {flag}"),
        UsageReason::InvalidValue(flag) => format!("invalid value for flag: {flag}"),
        UsageReason::FlagNotAllowed(flag) => format!("flag not allowed: {flag}"),
        UsageReason::MissingExpiry => "missing required flag: --ttl or --expires-at".to_string(),
        UsageReason::ExclusiveExpiry => "conflicting flags: --ttl and --expires-at".to_string(),
        UsageReason::ExclusiveFromTo => "conflicting flags: --from and --to".to_string(),
        UsageReason::MissingArgument(name) => format!("missing argument: {name}"),
        UsageReason::UnexpectedArgument(arg) => format!("unexpected argument: {arg}"),
        UsageReason::InvalidArgument(arg) => format!("invalid argument: {arg}"),
    }
}

fn count_flags(argv: &[String], pred: fn(&str) -> bool) -> usize {
    argv.iter().filter(|t| pred(t)).count()
}

fn first_match(argv: &[String], pred: fn(&str) -> bool) -> Option<String> {
    argv.iter().find(|t| pred(t)).cloned()
}

fn flag_dup(name: &str, raw: &RawFlags) -> bool {
    match name {
        "--db" => raw.db.is_some(),
        "--now" => raw.now.is_some(),
        "--format" => raw.format.is_some(),
        "--value" => raw.value.is_some(),
        "--limit" => raw.limit.is_some(),
        "--from" => raw.from_node.is_some(),
        "--to" => raw.to_node.is_some(),
        "--expires-at" => raw.expires_at.is_some(),
        "--ttl" => raw.ttl.is_some(),
        "--claim-id" => raw.claim_id.is_some(),
        "--after" => raw.after.is_some(),
        "--view" => raw.view.is_some(),
        _ => false,
    }
}

fn diagnose_flag_value(name: &str, value: &str, raw: &RawFlags) -> Option<UsageReason> {
    if flag_dup(name, raw) {
        return Some(UsageReason::DuplicateFlag(name.to_string()));
    }
    let mut probe = raw.clone();
    if apply_named_flag(name, value, &mut probe).is_none() {
        Some(UsageReason::InvalidValue(name.to_string()))
    } else {
        None
    }
}

fn diagnose_flags(flags: &[String], mut raw: RawFlags) -> Result<RawFlags, UsageReason> {
    let mut i = 0;
    while i < flags.len() {
        let flag = &flags[i];
        let (name, eqv) = split_eq_flag(flag);
        if is_help_flag(flag) || flag.starts_with("--help=") {
            return Err(UsageReason::FlagNotAllowed("--help".to_string()));
        }
        if is_version_flag(flag) || flag.starts_with("--version=") {
            return Err(UsageReason::FlagNotAllowed("--version".to_string()));
        }
        if !is_known_flag(&name) {
            return Err(UsageReason::UnknownFlag(name));
        }
        match eqv {
            Some(value) => {
                if let Some(reason) = diagnose_flag_value(&name, &value, &raw) {
                    return Err(reason);
                }
                apply_named_flag(&name, &value, &mut raw)
                    .ok_or_else(|| UsageReason::InvalidValue(name.clone()))?;
                i += 1;
            }
            None => {
                let Some(value) = flags.get(i + 1) else {
                    return Err(UsageReason::MissingValue(name));
                };
                if let Some(reason) = diagnose_flag_value(&name, value, &raw) {
                    return Err(reason);
                }
                apply_named_flag(&name, value, &mut raw)
                    .ok_or_else(|| UsageReason::InvalidValue(name.clone()))?;
                i += 2;
            }
        }
    }
    Ok(raw)
}

fn first_disallowed(space: &str, action: &str, raw: &RawFlags) -> Option<String> {
    match (space, action) {
        ("node", "record") => first_disallowed_record(raw),
        ("node", "list") | ("node", "unclaimed") => first_disallowed_node_list(raw),
        ("node", "ready") => first_disallowed_node_ready(raw),
        ("node", "get") => first_disallowed_node_get(raw),
        ("edge", "list") => first_disallowed_edge_list(raw),
        ("claim", "acquire") | ("claim", "transfer") => first_disallowed_claim(raw),
        ("event", "list") => first_disallowed_event(raw),
        _ => first_disallowed_plain(raw),
    }
}

fn first_disallowed_record(raw: &RawFlags) -> Option<String> {
    if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.limit.is_some() {
        Some("--limit".to_string())
    } else {
        first_edge_claim_event_extra(raw)
    }
}

fn first_extra_flags(raw: &RawFlags) -> Option<String> {
    if raw.view.is_some() {
        Some("--view".to_string())
    } else if !raw.depends_on.is_empty() {
        Some("--depends-on".to_string())
    } else if !raw.done_kind.is_empty() {
        Some("--done-kind".to_string())
    } else {
        None
    }
}

fn first_ready_flags(raw: &RawFlags) -> Option<String> {
    if !raw.depends_on.is_empty() {
        Some("--depends-on".to_string())
    } else if !raw.done_kind.is_empty() {
        Some("--done-kind".to_string())
    } else {
        None
    }
}

fn first_edge_claim_event_extra(raw: &RawFlags) -> Option<String> {
    first_edge_claim_event(raw).or_else(|| first_extra_flags(raw))
}

fn first_edge_claim_event(raw: &RawFlags) -> Option<String> {
    if raw.from_node.is_some() {
        Some("--from".to_string())
    } else if raw.to_node.is_some() {
        Some("--to".to_string())
    } else if raw.expires_at.is_some() {
        Some("--expires-at".to_string())
    } else if raw.ttl.is_some() {
        Some("--ttl".to_string())
    } else if raw.claim_id.is_some() {
        Some("--claim-id".to_string())
    } else if raw.after.is_some() {
        Some("--after".to_string())
    } else {
        None
    }
}

fn first_disallowed_node_list(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else {
        first_edge_claim_event(raw).or_else(|| first_ready_flags(raw))
    }
}

fn first_disallowed_node_ready(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else {
        first_edge_claim_event(raw)
    }
}

fn first_disallowed_node_get(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.limit.is_some() {
        Some("--limit".to_string())
    } else {
        first_edge_claim_event(raw).or_else(|| first_ready_flags(raw))
    }
}

fn first_disallowed_edge_list(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.limit.is_some() {
        Some("--limit".to_string())
    } else if raw.expires_at.is_some() {
        Some("--expires-at".to_string())
    } else if raw.ttl.is_some() {
        Some("--ttl".to_string())
    } else if raw.claim_id.is_some() {
        Some("--claim-id".to_string())
    } else if raw.after.is_some() {
        Some("--after".to_string())
    } else {
        first_extra_flags(raw)
    }
}

fn first_disallowed_claim(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.limit.is_some() {
        Some("--limit".to_string())
    } else if raw.from_node.is_some() {
        Some("--from".to_string())
    } else if raw.to_node.is_some() {
        Some("--to".to_string())
    } else if raw.after.is_some() {
        Some("--after".to_string())
    } else {
        first_extra_flags(raw)
    }
}

fn first_disallowed_event(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.from_node.is_some() {
        Some("--from".to_string())
    } else if raw.to_node.is_some() {
        Some("--to".to_string())
    } else if raw.expires_at.is_some() {
        Some("--expires-at".to_string())
    } else if raw.ttl.is_some() {
        Some("--ttl".to_string())
    } else if raw.claim_id.is_some() {
        Some("--claim-id".to_string())
    } else {
        first_extra_flags(raw)
    }
}

fn first_disallowed_plain(raw: &RawFlags) -> Option<String> {
    if raw.value.is_some() {
        Some("--value".to_string())
    } else if !raw.all_of.is_empty() {
        Some("--all-of".to_string())
    } else if !raw.none_of.is_empty() {
        Some("--none-of".to_string())
    } else if raw.limit.is_some() {
        Some("--limit".to_string())
    } else {
        first_edge_claim_event_extra(raw)
    }
}

fn expected_positionals(space: &str, action: &str) -> &'static [&'static str] {
    match (space, action) {
        ("vocab", "add") | ("vocab", "retire") => &["kind"],
        ("node", "record") => &["node_id", "kind"],
        ("node", "retire") | ("node", "get") | ("node", "history") => &["node_id"],
        ("edge", "record") => &["edge_id", "src_node_id", "dst_node_id", "kind"],
        ("edge", "retire") => &["edge_id", "src_node_id", "dst_node_id"],
        ("edge", "get") => &["edge_id"],
        ("claim", "acquire") => &["node_id", "holder"],
        ("claim", "retire") => &["claim_id"],
        ("claim", "transfer") => &["claim_id", "holder"],
        ("claim", "get") | ("claim", "history") => &["node_id"],
        _ => &[],
    }
}

fn diagnose_positionals(space: &str, action: &str, pos: &[String]) -> UsageReason {
    let need = expected_positionals(space, action);
    if pos.len() < need.len() {
        return UsageReason::MissingArgument(need[pos.len()].to_string());
    }
    if pos.len() > need.len() {
        return UsageReason::UnexpectedArgument(pos[need.len()].clone());
    }
    if space == "claim" && (action == "retire" || action == "transfer") {
        let cid = pos.first().cloned().unwrap_or_default();
        return UsageReason::InvalidArgument(cid);
    }
    UsageReason::InvalidArgument(pos.first().cloned().unwrap_or_default())
}

fn diagnose_constraints(space: &str, action: &str, raw: &RawFlags) -> Option<UsageReason> {
    if space == "edge" && action == "list" && raw.from_node.is_some() && raw.to_node.is_some() {
        return Some(UsageReason::ExclusiveFromTo);
    }
    if space == "claim" && (action == "acquire" || action == "transfer") {
        return match (raw.expires_at, raw.ttl) {
            (Some(_), Some(_)) => Some(UsageReason::ExclusiveExpiry),
            (None, None) => Some(UsageReason::MissingExpiry),
            _ => None,
        };
    }
    None
}

fn diagnose_leaf(space: &str, action: &str, rest: &[String], raw0: RawFlags) -> UsageReason {
    let (pos, flags) = take_positionals(rest);
    match diagnose_flags(&flags, raw0) {
        Err(reason) => reason,
        Ok(raw) => {
            if let Some(flag) = first_disallowed(space, action, &raw) {
                UsageReason::FlagNotAllowed(flag)
            } else if let Some(reason) = diagnose_constraints(space, action, &raw) {
                reason
            } else {
                diagnose_positionals(space, action, &pos)
            }
        }
    }
}

fn diagnose_shape(rest: &[String], raw0: RawFlags) -> UsageReason {
    match rest {
        [] => UsageReason::MissingCommand,
        [tok, more @ ..] if tok == "init" => diagnose_leaf("store", "init", more, raw0),
        [tok, more @ ..] if tok == "ready" => diagnose_leaf("node", "ready", more, raw0),
        [tok, ..] if is_flag(tok) => match diagnose_flags(rest, raw0) {
            Err(reason) => reason,
            Ok(_) => UsageReason::MissingCommand,
        },
        [tok, _more @ ..] if !is_help_space(tok) => UsageReason::UnknownCommand(tok.clone()),
        [_] => UsageReason::MissingArgument("action".to_string()),
        [_space, action, more @ ..] if is_flag(action) => {
            let mut flags = vec![action.clone()];
            flags.extend(more.iter().cloned());
            match diagnose_flags(&flags, raw0) {
                Err(reason) => reason,
                Ok(_) => UsageReason::MissingArgument("action".to_string()),
            }
        }
        [space, action, _more @ ..] if !is_help_leaf(space, action) => {
            UsageReason::UnknownCommand(action.clone())
        }
        [space, action, more @ ..] => diagnose_leaf(space, action, more, raw0),
    }
}

fn diagnose_help_pos(pos: &[String]) -> UsageReason {
    match pos {
        [] => UsageReason::MissingCommand,
        [init] if init == "init" => UsageReason::MissingCommand,
        [ready] if ready == "ready" => UsageReason::MissingCommand,
        [space] if is_help_space(space) => UsageReason::MissingCommand,
        [space] => UsageReason::UnknownCommand(space.clone()),
        [space, action] if is_help_leaf(space, action) => UsageReason::MissingCommand,
        [space, action] if is_help_space(space) => UsageReason::UnknownCommand(action.clone()),
        [space, _] => UsageReason::UnknownCommand(space.clone()),
        [extra, ..] => UsageReason::UnexpectedArgument(extra.clone()),
    }
}

fn diagnose_help_walk(argv: &[String], mut raw: RawFlags) -> Result<Vec<String>, UsageReason> {
    let mut pos = Vec::new();
    let mut i = 0;
    while i < argv.len() {
        let t = &argv[i];
        if is_help_flag(t) {
            i += 1;
            continue;
        }
        if is_version_flag(t) {
            return Err(UsageReason::FlagNotAllowed(t.clone()));
        }
        if t.starts_with("--help=") {
            return Err(UsageReason::UnknownFlag("--help".to_string()));
        }
        if t.starts_with("--version=") {
            return Err(UsageReason::UnknownFlag("--version".to_string()));
        }
        let (name, eqv) = split_eq_flag(t);
        if is_global_name(&name) {
            i = diagnose_help_global(argv, i, &name, eqv, &mut raw)?;
            continue;
        }
        if is_flag(t) {
            if is_known_flag(&name) {
                return Err(UsageReason::FlagNotAllowed(name));
            }
            return Err(UsageReason::UnknownFlag(name));
        }
        pos.push(t.clone());
        i += 1;
    }
    Ok(pos)
}

fn diagnose_help_global(
    argv: &[String],
    i: usize,
    name: &str,
    eqv: Option<String>,
    raw: &mut RawFlags,
) -> Result<usize, UsageReason> {
    match eqv {
        Some(value) => {
            if let Some(reason) = diagnose_flag_value(name, &value, raw) {
                return Err(reason);
            }
            apply_named_flag(name, &value, raw)
                .ok_or_else(|| UsageReason::InvalidValue(name.to_string()))?;
            Ok(i + 1)
        }
        None => {
            let Some(value) = argv.get(i + 1) else {
                return Err(UsageReason::MissingValue(name.to_string()));
            };
            if let Some(reason) = diagnose_flag_value(name, value, raw) {
                return Err(reason);
            }
            apply_named_flag(name, value, raw)
                .ok_or_else(|| UsageReason::InvalidValue(name.to_string()))?;
            Ok(i + 2)
        }
    }
}

fn diagnose_help(argv: &[String]) -> UsageReason {
    let hc = count_flags(argv, is_help_flag);
    if hc > 1 {
        return UsageReason::DuplicateFlag("--help".to_string());
    }
    if let Some(v) = first_match(argv, is_version_flag) {
        return UsageReason::FlagNotAllowed(v);
    }
    match diagnose_help_walk(argv, RawFlags::empty()) {
        Err(reason) => reason,
        Ok(pos) => {
            let topic = if hc == 0 {
                drop_help_command(&pos)
            } else {
                pos
            };
            diagnose_help_pos(&topic)
        }
    }
}

fn diagnose_version(argv: &[String]) -> UsageReason {
    match argv {
        [] => UsageReason::MissingCommand,
        [tok, rest @ ..] if is_version_flag(tok) => match rest {
            [] => UsageReason::MissingCommand,
            [extra, ..] if is_help_flag(extra) => UsageReason::FlagNotAllowed(extra.clone()),
            [extra, ..] if is_flag(extra) => {
                let (name, _) = split_eq_flag(extra);
                if is_known_flag(&name) {
                    UsageReason::FlagNotAllowed(name)
                } else {
                    UsageReason::UnknownFlag(name)
                }
            }
            [extra, ..] => UsageReason::UnexpectedArgument(extra.clone()),
        },
        [tok, ..] => UsageReason::UnexpectedArgument(tok.clone()),
    }
}

fn help_requested(argv: &[String]) -> bool {
    if count_flags(argv, is_help_flag) > 0 {
        return true;
    }
    matches!(
        take_global_tokens(argv).1.first().map(String::as_str),
        Some("help")
    )
}

fn diagnose_usage(argv: &[String]) -> UsageReason {
    if help_requested(argv) {
        return diagnose_help(argv);
    }
    if count_flags(argv, is_version_flag) > 0 || argv.iter().any(|t| t.starts_with("--version=")) {
        return diagnose_version(argv);
    }
    let (lead, rest) = take_global_tokens(argv);
    match diagnose_flags(&lead, RawFlags::empty()) {
        Err(reason) => reason,
        Ok(raw0) => diagnose_shape(&rest, raw0),
    }
}
