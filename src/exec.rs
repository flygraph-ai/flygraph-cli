use std::fs;
use std::path::Path;

use flygraph_core::{EventId, GraphStore, StoreError, Uuid};

use crate::args::{
    CliCmd, EdgeDir, MISSING_DB, Parsed, USAGE_INVALID, USAGE_OVERFLOW, parse_args,
    requested_format, resolve_expiry, resolve_now, resolve_target, usage_message,
};
use crate::format::{
    OutputFormat, VERSION_TEXT, help_text, render_claim_get, render_claim_history,
    render_claim_write_ok, render_claims, render_clock, render_edge_get, render_edges,
    render_error, render_events, render_init_ok, render_node_history, render_nodes, render_vocab,
    render_write_ok, terminate,
};

pub struct Runtime {
    pub clock: i64,
    pub uuid: String,
    pub env_db: Option<String>,
}

pub struct CliResult {
    pub code: i32,
    pub stdout: String,
    pub stderr: String,
}

pub fn run(argv: &[String], runtime: &Runtime) -> CliResult {
    match parse_args(argv) {
        Err(reason) => usage_reason(requested_format(argv), &reason),
        Ok(Parsed::Help(topic)) => ok(help_text(&topic)),
        Ok(Parsed::Version) => ok(VERSION_TEXT.to_string()),
        Ok(Parsed::Command(cmd)) => run_command(&cmd, runtime),
    }
}

fn run_command(cmd: &CliCmd, runtime: &Runtime) -> CliResult {
    let path = resolve_target(cmd.utility().db.as_deref(), runtime.env_db.as_deref());
    let now = resolve_now(cmd.utility().now, runtime.clock);
    match open_for(cmd, &path) {
        Err(result) => result,
        Ok(mut store) => exec_open(cmd, runtime, &path, now, &mut store),
    }
}

fn open_for(cmd: &CliCmd, path: &str) -> Result<GraphStore, CliResult> {
    if cmd.is_store_init() {
        open_init(path, cmd.utility().format)
    } else {
        open_existing(path, cmd.utility().format)
    }
}

fn open_init(path: &str, fmt: OutputFormat) -> Result<GraphStore, CliResult> {
    ensure_parent(path, fmt)?;
    GraphStore::open(path).map_err(|error| store_fail(fmt, error))
}

fn open_existing(path: &str, fmt: OutputFormat) -> Result<GraphStore, CliResult> {
    match Path::new(path).try_exists() {
        Ok(true) => open_initialized(path, fmt),
        Ok(false) => Err(not_found(fmt)),
        Err(error) => Err(storage_io(fmt, &error)),
    }
}

fn open_initialized(path: &str, fmt: OutputFormat) -> Result<GraphStore, CliResult> {
    match fs::metadata(path) {
        Ok(meta) if meta.is_file() && meta.len() == 0 => {
            Err(err(fmt, 6, "STORAGE: database file is empty"))
        }
        Ok(_) => GraphStore::open(path).map_err(|error| store_fail(fmt, error)),
        Err(error) => Err(storage_io(fmt, &error)),
    }
}

fn ensure_parent(path: &str, fmt: OutputFormat) -> Result<(), CliResult> {
    let Some(parent) = Path::new(path).parent() else {
        return Ok(());
    };
    if parent.as_os_str().is_empty() {
        return Ok(());
    }
    fs::create_dir_all(parent).map_err(|error| storage_io(fmt, &error))
}

fn exec_open(
    cmd: &CliCmd,
    runtime: &Runtime,
    path: &str,
    now: i64,
    store: &mut GraphStore,
) -> CliResult {
    match cmd {
        CliCmd::StoreInit(u) => ok(render_init_ok(u.format, path)),
        _ if is_read(cmd) => exec_read(cmd, now, store),
        _ => exec_write(cmd, runtime, now, store),
    }
}

fn is_read(cmd: &CliCmd) -> bool {
    matches!(
        cmd,
        CliCmd::StoreClock(_)
            | CliCmd::VocabList(_)
            | CliCmd::NodeGet(_, _)
            | CliCmd::NodeList(_, _, _, _)
            | CliCmd::NodeUnclaimed(_, _, _, _)
            | CliCmd::NodeReady(_, _, _, _, _, _)
            | CliCmd::NodeHistory(_, _)
            | CliCmd::EdgeGet(_, _)
            | CliCmd::EdgeList(_, _)
            | CliCmd::ClaimList(_)
            | CliCmd::ClaimGet(_, _)
            | CliCmd::ClaimHistory(_, _)
            | CliCmd::EventList(_, _, _)
    )
}

fn exec_read(cmd: &CliCmd, now: i64, store: &GraphStore) -> CliResult {
    match cmd {
        CliCmd::StoreClock(u) => read_clock(store, u.format),
        CliCmd::VocabList(u) => read_vocab(store, u.format),
        CliCmd::NodeGet(nid, u) => read_node(store, nid, u.format, u.view),
        CliCmd::NodeList(all_of, none_of, limit, u) => {
            read_node_list(store, all_of, none_of, *limit, u.format, u.view)
        }
        CliCmd::NodeUnclaimed(all_of, none_of, limit, u) => {
            read_unclaimed(store, all_of, none_of, now, *limit, u.format, u.view)
        }
        CliCmd::NodeReady(_, _, _, _, _, _) => read_ready(store, cmd, now),
        CliCmd::NodeHistory(nid, u) => read_node_history(store, nid, u.format),
        CliCmd::EdgeGet(eid, u) => read_edge(store, eid, u.format),
        CliCmd::EdgeList(dir, u) => read_edge_list(store, dir, u.format),
        CliCmd::ClaimList(u) => read_claims(store, now, u.format),
        CliCmd::ClaimGet(nid, u) => read_claim(store, nid, now, u.format),
        CliCmd::ClaimHistory(nid, u) => read_claim_history(store, nid, u.format),
        CliCmd::EventList(after, limit, u) => read_events(store, *after, *limit, u.format),
        _ => usage_invalid(cmd.utility().format),
    }
}

fn read_clock(store: &GraphStore, fmt: OutputFormat) -> CliResult {
    match store.last_recorded_at() {
        Ok(last) => ok(render_clock(fmt, last)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_vocab(store: &GraphStore, fmt: OutputFormat) -> CliResult {
    match store.vocabulary() {
        Ok(state) => ok(render_vocab(fmt, state.version, &state.kinds)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_node(
    store: &GraphStore,
    nid: &str,
    fmt: OutputFormat,
    view: crate::format::NodeView,
) -> CliResult {
    match store.active_node(nid) {
        Ok(rows) => ok(render_nodes(fmt, view, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_node_list(
    store: &GraphStore,
    all_of: &[String],
    none_of: &[String],
    limit: u64,
    fmt: OutputFormat,
    view: crate::format::NodeView,
) -> CliResult {
    let rows = if all_of.is_empty() && none_of.is_empty() && limit == crate::args::DEFAULT_LIMIT {
        store.active_nodes()
    } else {
        store.nodes_by_kinds(&as_strs(all_of), &as_strs(none_of), limit_u32(limit))
    };
    match rows {
        Ok(rows) => ok(render_nodes(fmt, view, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_unclaimed(
    store: &GraphStore,
    all_of: &[String],
    none_of: &[String],
    now: i64,
    limit: u64,
    fmt: OutputFormat,
    view: crate::format::NodeView,
) -> CliResult {
    match store.unclaimed_nodes(&as_strs(all_of), &as_strs(none_of), now, limit_u32(limit)) {
        Ok(rows) => ok(render_nodes(fmt, view, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_ready(store: &GraphStore, cmd: &CliCmd, now: i64) -> CliResult {
    let CliCmd::NodeReady(_, _, _, _, _, u) = cmd else {
        return usage_invalid(cmd.utility().format);
    };
    match ready_rows(store, cmd, now) {
        Ok(rows) => ok(render_nodes(u.format, u.view, &rows)),
        Err(error) => store_fail(u.format, error),
    }
}

fn ready_rows(
    store: &GraphStore,
    cmd: &CliCmd,
    now: i64,
) -> Result<Vec<flygraph_core::NodeRow>, flygraph_core::StoreError> {
    let CliCmd::NodeReady(all_of, none_of, depends_on, done_kind, limit, _) = cmd else {
        return Ok(Vec::new());
    };
    if depends_on.is_empty() {
        return store.unclaimed_nodes(&as_strs(all_of), &as_strs(none_of), now, limit_u32(*limit));
    }
    let candidates = store.unclaimed_nodes(&as_strs(all_of), &as_strs(none_of), now, u32::MAX)?;
    let edges = store.active_edges()?;
    let active = store.active_nodes()?;
    let ids = ready_ids(&candidates, &edges, &active, depends_on, done_kind);
    Ok(limit_ready_rows(&candidates, &ids, *limit))
}

fn ready_ids(
    candidates: &[flygraph_core::NodeRow],
    edges: &[flygraph_core::EdgeRow],
    active: &[flygraph_core::NodeRow],
    depends_on: &[String],
    done_kind: &[String],
) -> Vec<String> {
    let mut ids = Vec::new();
    for row in candidates {
        if ids.iter().any(|id| id == &row.node_id) {
            continue;
        }
        if !node_blocked(&row.node_id, edges, active, depends_on, done_kind) {
            ids.push(row.node_id.clone());
        }
    }
    ids
}

fn node_blocked(
    nid: &str,
    edges: &[flygraph_core::EdgeRow],
    active: &[flygraph_core::NodeRow],
    depends_on: &[String],
    done_kind: &[String],
) -> bool {
    edges.iter().any(|edge| {
        edge.src_node_id == nid
            && depends_on.iter().any(|k| k == &edge.kind)
            && !dst_done(&edge.dst_node_id, active, done_kind)
    })
}

fn dst_done(nid: &str, active: &[flygraph_core::NodeRow], done_kind: &[String]) -> bool {
    done_kind.iter().any(|kind| {
        active
            .iter()
            .any(|row| row.node_id == nid && row.kind == *kind)
    })
}

fn limit_ready_rows(
    candidates: &[flygraph_core::NodeRow],
    ids: &[String],
    limit: u64,
) -> Vec<flygraph_core::NodeRow> {
    let keep = ids.iter().take(limit as usize);
    let keep: Vec<&String> = keep.collect();
    candidates
        .iter()
        .filter(|row| keep.contains(&&row.node_id))
        .cloned()
        .collect()
}

fn read_node_history(store: &GraphStore, nid: &str, fmt: OutputFormat) -> CliResult {
    match store.node_history(nid) {
        Ok(rows) => ok(render_node_history(fmt, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_edge(store: &GraphStore, eid: &str, fmt: OutputFormat) -> CliResult {
    match store.active_edge(eid) {
        Ok(row) => ok(render_edge_get(fmt, row.as_ref())),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_edge_list(store: &GraphStore, dir: &EdgeDir, fmt: OutputFormat) -> CliResult {
    let rows = match dir {
        EdgeDir::All => store.active_edges(),
        EdgeDir::FromNode(nid) => store.edges_from(nid),
        EdgeDir::ToNode(nid) => store.edges_to(nid),
    };
    match rows {
        Ok(rows) => ok(render_edges(fmt, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_claims(store: &GraphStore, now: i64, fmt: OutputFormat) -> CliResult {
    match store.active_claims(now) {
        Ok(rows) => ok(render_claims(fmt, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_claim(store: &GraphStore, nid: &str, now: i64, fmt: OutputFormat) -> CliResult {
    match store.active_lease(nid, now) {
        Ok(row) => ok(render_claim_get(fmt, row.as_ref())),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_claim_history(store: &GraphStore, nid: &str, fmt: OutputFormat) -> CliResult {
    match store.claim_history(nid) {
        Ok(rows) => ok(render_claim_history(fmt, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn read_events(store: &GraphStore, after: u64, limit: u64, fmt: OutputFormat) -> CliResult {
    let after_id = EventId(i64::try_from(after).unwrap_or(i64::MAX));
    match store.events_after(after_id, limit_u32(limit)) {
        Ok(rows) => ok(render_events(fmt, &rows)),
        Err(error) => store_fail(fmt, error),
    }
}

fn exec_write(cmd: &CliCmd, runtime: &Runtime, now: i64, store: &mut GraphStore) -> CliResult {
    match cmd {
        CliCmd::ClaimAcquire(_, _, exp, _, _) | CliCmd::ClaimTransfer(_, _, exp, _, _) => {
            write_claim(cmd, runtime, now, store, exp)
        }
        _ => write_plain(cmd, now, store),
    }
}

fn write_claim(
    cmd: &CliCmd,
    runtime: &Runtime,
    now: i64,
    store: &mut GraphStore,
    exp: &crate::args::ExpirySpec,
) -> CliResult {
    match resolve_expiry(now, exp) {
        None => err(cmd.utility().format, 2, USAGE_OVERFLOW),
        Some(expires_at) => apply_claim_write(cmd, runtime, now, store, expires_at),
    }
}

fn apply_claim_write(
    cmd: &CliCmd,
    runtime: &Runtime,
    now: i64,
    store: &mut GraphStore,
    expires_at: i64,
) -> CliResult {
    match cmd {
        CliCmd::ClaimAcquire(nid, holder, _, cid, u) => {
            let claim_id = match claim_uuid(cid.as_deref(), &runtime.uuid, u.format) {
                Ok(id) => id,
                Err(result) => return result,
            };
            finish_claim_write(
                store.acquire_claim(now, nid, holder, expires_at, claim_id),
                u.format,
                &claim_id.to_string(),
            )
        }
        CliCmd::ClaimTransfer(old, holder, _, cid, u) => TransferReq {
            store,
            runtime,
            now,
            old,
            holder,
            cid: cid.as_deref(),
            expires_at,
            fmt: u.format,
        }
        .run(),
        _ => usage_invalid(cmd.utility().format),
    }
}

struct TransferReq<'a> {
    store: &'a mut GraphStore,
    runtime: &'a Runtime,
    now: i64,
    old: &'a str,
    holder: &'a str,
    cid: Option<&'a str>,
    expires_at: i64,
    fmt: OutputFormat,
}

impl TransferReq<'_> {
    fn run(self) -> CliResult {
        let old_id = match parse_uuid(self.old, self.fmt) {
            Ok(id) => id,
            Err(result) => return result,
        };
        let new_id = match claim_uuid(self.cid, &self.runtime.uuid, self.fmt) {
            Ok(id) => id,
            Err(result) => return result,
        };
        finish_claim_write(
            self.store
                .transfer_claim(self.now, old_id, self.holder, self.expires_at, new_id),
            self.fmt,
            &new_id.to_string(),
        )
    }
}

fn write_plain(cmd: &CliCmd, now: i64, store: &mut GraphStore) -> CliResult {
    match cmd {
        CliCmd::VocabAdd(kind, u) => finish_write(store.add_kind(now, kind), u.format),
        CliCmd::VocabRetire(kind, u) => finish_write(store.retire_kind(now, kind), u.format),
        CliCmd::NodeRecord(nid, kind, value, u) => finish_write(
            store.record_node(now, nid, kind, value.as_deref()),
            u.format,
        ),
        CliCmd::NodeRetire(nid, u) => finish_write(
            store.record_node(now, nid, "flygraph:retired", None),
            u.format,
        ),
        CliCmd::EdgeRecord(eid, src, dst, kind, u) => {
            finish_write(store.record_edge(now, eid, src, dst, kind), u.format)
        }
        CliCmd::EdgeRetire(eid, src, dst, u) => finish_write(
            store.record_edge(now, eid, src, dst, "flygraph:retired"),
            u.format,
        ),
        CliCmd::ClaimRetire(cid, u) => retire_claim_now(store, now, cid, u.format),
        _ => usage_invalid(cmd.utility().format),
    }
}

fn retire_claim_now(store: &mut GraphStore, now: i64, cid: &str, fmt: OutputFormat) -> CliResult {
    match parse_uuid(cid, fmt) {
        Ok(id) => finish_write(store.retire_claim(now, id), fmt),
        Err(result) => result,
    }
}

fn finish_write(result: Result<EventId, StoreError>, fmt: OutputFormat) -> CliResult {
    match result {
        Ok(eid) => ok(render_write_ok(fmt, eid)),
        Err(error) => store_fail(fmt, error),
    }
}

fn finish_claim_write(
    result: Result<EventId, StoreError>,
    fmt: OutputFormat,
    claim_id: &str,
) -> CliResult {
    match result {
        Ok(eid) => ok(render_claim_write_ok(fmt, eid, claim_id)),
        Err(error) => store_fail(fmt, error),
    }
}

fn claim_uuid(explicit: Option<&str>, fresh: &str, fmt: OutputFormat) -> Result<Uuid, CliResult> {
    match explicit {
        Some(cid) => parse_uuid(cid, fmt),
        None => parse_uuid(&crate::args::normalize_uuid(fresh), fmt),
    }
}

fn parse_uuid(text: &str, fmt: OutputFormat) -> Result<Uuid, CliResult> {
    Uuid::parse_str(text).map_err(|_| usage_invalid(fmt))
}

fn as_strs(items: &[String]) -> Vec<&str> {
    items.iter().map(String::as_str).collect()
}

fn limit_u32(limit: u64) -> u32 {
    u32::try_from(limit).unwrap_or(u32::MAX)
}

fn store_fail(fmt: OutputFormat, error: StoreError) -> CliResult {
    let code = match &error {
        StoreError::NotFound(_) => 3,
        StoreError::ClaimConflict(_) => 4,
        StoreError::InvariantViolation(_) => 5,
        StoreError::Storage(_) => 6,
        _ => 6,
    };
    err(fmt, code, &error.to_string())
}

fn ok(stdout: String) -> CliResult {
    CliResult {
        code: 0,
        stdout: terminate(stdout),
        stderr: String::new(),
    }
}

fn err(fmt: OutputFormat, code: i32, stderr: &str) -> CliResult {
    CliResult {
        code,
        stdout: String::new(),
        stderr: terminate(render_error(fmt, code, stderr)),
    }
}

fn usage_reason(fmt: OutputFormat, reason: &crate::args::UsageReason) -> CliResult {
    err(fmt, 2, &format!("USAGE: {}", usage_message(reason)))
}

fn usage_invalid(fmt: OutputFormat) -> CliResult {
    err(fmt, 2, USAGE_INVALID)
}

fn not_found(fmt: OutputFormat) -> CliResult {
    err(fmt, 3, MISSING_DB)
}

fn storage_io(fmt: OutputFormat, error: &std::io::Error) -> CliResult {
    err(fmt, 6, &format!("STORAGE: {error}"))
}
