use crate::format::OutputFormat;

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

fn parse_help(argv: &[String]) -> Option<HelpTopic> {
    match argv {
        [flag] if flag == "--help" => Some(HelpTopic::Root),
        [init, flag] if init == "init" && flag == "--help" => {
            Some(HelpTopic::Leaf("store".to_string(), "init".to_string()))
        }
        [space, flag] if flag == "--help" && is_help_space(space) => {
            Some(HelpTopic::Space(space.clone()))
        }
        [space, action, flag] if flag == "--help" && is_help_leaf(space, action) => {
            Some(HelpTopic::Leaf(space.clone(), action.clone()))
        }
        _ => None,
    }
}

pub fn requested_format(argv: &[String]) -> OutputFormat {
    let mut fmt = OutputFormat::Json;
    let mut i = 0;
    while i < argv.len() {
        fmt = scan_format_at(argv, i, fmt);
        i += 1;
    }
    fmt
}

fn scan_format_at(argv: &[String], i: usize, fmt: OutputFormat) -> OutputFormat {
    if argv.get(i).map(String::as_str) != Some("--format") {
        return fmt;
    }
    match argv.get(i + 1).map(String::as_str) {
        Some("text") => OutputFormat::Text,
        Some("json") => OutputFormat::Json,
        _ => fmt,
    }
}

pub fn parse_args(argv: &[String]) -> Result<Parsed, ()> {
    if let Some(topic) = parse_help(argv) {
        return Ok(Parsed::Help(topic));
    }
    if argv == ["--version"] {
        return Ok(Parsed::Version);
    }
    if let Some((head, rest)) = argv.split_first()
        && head == "init"
    {
        return parse_init_alias(rest);
    }
    parse_space_action(argv)
}

fn parse_init_alias(rest: &[String]) -> Result<Parsed, ()> {
    let (pos, flags) = take_positionals(rest);
    match parse_store("init", &pos, &flags) {
        Some(cmd) => Ok(Parsed::Command(cmd)),
        None => Err(()),
    }
}

fn parse_space_action(argv: &[String]) -> Result<Parsed, ()> {
    let [space, action, rest @ ..] = argv else {
        return Err(());
    };
    match parse_command(space, action, rest) {
        Some(cmd) => Ok(Parsed::Command(cmd)),
        None => Err(()),
    }
}

fn parse_command(space: &str, action: &str, rest: &[String]) -> Option<CliCmd> {
    let (pos, flags) = take_positionals(rest);
    parsed_for(space, action, &pos, &flags)
}

fn parsed_for(space: &str, action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    match space {
        "store" => parse_store(action, pos, flags),
        "vocab" => parse_vocab(action, pos, flags),
        "node" => parse_node(action, pos, flags),
        "edge" => parse_edge(action, pos, flags),
        "claim" => parse_claim(action, pos, flags),
        "event" => parse_event(action, pos, flags),
        _ => None,
    }
}

fn parse_store(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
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

fn parse_vocab(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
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

fn parse_node(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
    let u = utility_of(&raw);
    match action {
        "record" => parse_node_record(pos, &raw, u),
        "retire" => parse_node_one(pos, &raw, u, CliCmd::NodeRetire),
        "get" => parse_node_one(pos, &raw, u, CliCmd::NodeGet),
        "list" => parse_node_list(pos, &raw, u, false),
        "unclaimed" => parse_node_list(pos, &raw, u, true),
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
}

fn parse_edge(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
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
}

fn parse_claim(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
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
}

fn parse_claim_list(pos: &[String], raw: &RawFlags, u: UtilityFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::ClaimList(u))
}

fn parse_event(action: &str, pos: &[String], flags: &[String]) -> Option<CliCmd> {
    let raw = parse_flag_list(flags)?;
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
}

fn parse_flag_list(flags: &[String]) -> Option<RawFlags> {
    let mut raw = RawFlags::empty();
    let mut i = 0;
    while i < flags.len() {
        i = apply_flag_at(flags, i, &mut raw)?;
    }
    Some(raw)
}

fn apply_flag_at(flags: &[String], i: usize, raw: &mut RawFlags) -> Option<usize> {
    let flag = flags.get(i)?;
    let value = flags.get(i + 1)?;
    apply_named_flag(flag, value, raw)?;
    Some(i + 2)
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
    }
}

fn no_command_flags(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && no_edge_claim_event_flags(raw)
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
