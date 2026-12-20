#![allow(dead_code)]

use crate::common::{CliCommand, CliTraceOutput, StoreSetup};

const K_RETIRED: &str = "flygraph:retired";
const K_LEASE: &str = "flygraph:lease";
const RESERVED_PREFIX: &str = "flygraph:";
const DEFAULT_DB_PATH: &str = ".flygraph/flygraph.db";
const DEFAULT_LIMIT: u64 = 4294967295;
const VERSION_TEXT: &str = "flygraph 0.2.0";
const USAGE_OVERFLOW: &str = "USAGE: now + ttl overflow";
const USAGE_INVALID_WRITE: &str = "USAGE: invalid write";
const MISSING_DB: &str = "NOT_FOUND: database does not exist";

#[derive(Clone, Debug, Eq, PartialEq)]
enum VocabAction {
    Add,
    Retire,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct EventRow {
    event_id: u64,
    recorded_at: i64,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct VocabRow {
    event_id: u64,
    kind: String,
    action: VocabAction,
    version: u64,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct NodeRow {
    event_id: u64,
    node_id: String,
    kind: String,
    value: Option<String>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct EdgeRow {
    event_id: u64,
    edge_id: String,
    src_node_id: String,
    dst_node_id: String,
    kind: String,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct ClaimRow {
    event_id: u64,
    claim_id: String,
    node_id: String,
    holder: String,
    kind: String,
    expires_at: i64,
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum Change {
    Vocab(VocabRow),
    Node(NodeRow),
    Edge(EdgeRow),
    Claim(ClaimRow),
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct CoreState {
    events: Vec<EventRow>,
    vocab: Vec<VocabRow>,
    nodes: Vec<NodeRow>,
    edges: Vec<EdgeRow>,
    claims: Vec<ClaimRow>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum CoreError {
    Invariant(String),
    Conflict(String),
    NotFound(String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum WriteOp {
    AddKind(String),
    RetireKind(String),
    RecordNode(String, String, Option<String>),
    RecordEdge(String, String, String, String),
    AcquireClaim(String, String, i64, String),
    RetireClaim(String),
    TransferClaim(String, String, i64, String),
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum ExitCode {
    Ok = 0,
    UsageError = 2,
    NotFound = 3,
    Conflict = 4,
    InvariantViolation = 5,
    StorageError = 6,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum OutputFormat {
    Text,
    Json,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum NodeView {
    Rows,
    Nodes,
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum StoreSlot {
    Missing,
    Valid(CoreState),
    Corrupt(String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct CliState {
    stores: Vec<(String, StoreSlot)>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct CliEnv {
    argv: Vec<String>,
    env_db: Option<String>,
    sys_clock: i64,
    fresh_uuid: String,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct CliOutput {
    exit_code: ExitCode,
    stdout: Option<String>,
    stderr: Option<String>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct UtilityFlags {
    db: Option<String>,
    now: Option<i64>,
    format: OutputFormat,
    view: NodeView,
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum EdgeDir {
    All,
    FromNode(String),
    ToNode(String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum ExpirySpec {
    ExpiresAt(i64),
    Ttl(i64),
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum CliCmd {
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
enum HelpTopic {
    Root,
    Space(String),
    Leaf(String, String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum Parsed {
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

fn max_ts(a: i64, b: i64) -> i64 {
    if a <= b { b } else { a }
}

fn is_seed_kind(k: &str) -> bool {
    k == K_RETIRED || k == K_LEASE
}

fn is_reserved(k: &str) -> bool {
    k.starts_with(RESERVED_PREFIX)
}

fn prepend<T>(item: T, mut rest: Vec<T>) -> Vec<T> {
    rest.insert(0, item);
    rest
}

fn take_limit<T>(items: Vec<T>, limit: u64) -> Vec<T> {
    let n = usize::try_from(limit).unwrap_or(usize::MAX);
    items.into_iter().take(n).collect()
}

impl CoreState {
    fn init(t0: i64) -> Self {
        Self {
            events: vec![EventRow {
                event_id: 1,
                recorded_at: t0,
            }],
            vocab: vec![
                VocabRow {
                    event_id: 1,
                    kind: K_LEASE.to_string(),
                    action: VocabAction::Add,
                    version: 1,
                },
                VocabRow {
                    event_id: 1,
                    kind: K_RETIRED.to_string(),
                    action: VocabAction::Add,
                    version: 1,
                },
            ],
            nodes: Vec::new(),
            edges: Vec::new(),
            claims: Vec::new(),
        }
    }

    fn last_event_id(&self) -> u64 {
        self.events.first().map(|e| e.event_id).unwrap_or(0)
    }

    fn last_recorded_at(&self) -> i64 {
        self.events.first().map(|e| e.recorded_at).unwrap_or(0)
    }

    fn vocab_version(&self) -> u64 {
        self.vocab.first().map(|v| v.version).unwrap_or(0)
    }

    fn kind_exists(&self, k: &str) -> bool {
        self.vocab.iter().any(|v| v.kind == k)
    }

    fn kind_retired(&self, k: &str) -> bool {
        self.vocab
            .iter()
            .any(|v| v.kind == k && v.action == VocabAction::Retire)
    }

    fn kind_active(&self, k: &str) -> bool {
        self.kind_exists(k) && !self.kind_retired(k)
    }

    fn active_vocabulary(&self) -> Vec<String> {
        self.vocab
            .iter()
            .filter(|v| v.action == VocabAction::Add && !self.kind_retired(&v.kind))
            .map(|v| v.kind.clone())
            .collect()
    }

    fn node_exists(&self, nid: &str) -> bool {
        self.nodes.iter().any(|n| n.node_id == nid)
    }

    fn node_retired(&self, nid: &str) -> bool {
        self.nodes
            .iter()
            .any(|n| n.node_id == nid && n.kind == K_RETIRED)
    }

    fn node_active(&self, nid: &str) -> bool {
        self.node_exists(nid) && !self.node_retired(nid)
    }

    fn active_nodes(&self) -> Vec<NodeRow> {
        let mut seen: Vec<(String, String)> = Vec::new();
        let mut out = Vec::new();
        for row in &self.nodes {
            if self.skip_active_node(row, &seen) {
                continue;
            }
            seen.push((row.node_id.clone(), row.kind.clone()));
            out.push(row.clone());
        }
        out
    }

    fn skip_active_node(&self, row: &NodeRow, seen: &[(String, String)]) -> bool {
        self.node_retired(&row.node_id)
            || seen
                .iter()
                .any(|(id, kind)| id == &row.node_id && kind == &row.kind)
    }

    fn edge_exists(&self, eid: &str) -> bool {
        self.edges.iter().any(|e| e.edge_id == eid)
    }

    fn edge_retired(&self, eid: &str) -> bool {
        self.edges
            .iter()
            .any(|e| e.edge_id == eid && e.kind == K_RETIRED)
    }

    fn edge_endpoints(&self, eid: &str) -> Option<(String, String)> {
        self.edges
            .iter()
            .find(|e| e.edge_id == eid)
            .map(|e| (e.src_node_id.clone(), e.dst_node_id.clone()))
    }

    fn edge_endpoints_mismatch(&self, eid: &str, src: &str, dst: &str) -> bool {
        match self.edge_endpoints(eid) {
            Some((esrc, edst)) => esrc != src || edst != dst,
            None => false,
        }
    }

    fn active_edges(&self) -> Vec<EdgeRow> {
        let mut seen: Vec<String> = Vec::new();
        let mut out = Vec::new();
        for row in &self.edges {
            self.consider_active_edge(row, &mut seen, &mut out);
        }
        out
    }

    fn consider_active_edge(&self, row: &EdgeRow, seen: &mut Vec<String>, out: &mut Vec<EdgeRow>) {
        if self.edge_retired(&row.edge_id) || seen.iter().any(|id| id == &row.edge_id) {
            return;
        }
        seen.push(row.edge_id.clone());
        if self.node_active(&row.src_node_id) && self.node_active(&row.dst_node_id) {
            out.push(row.clone());
        }
    }

    fn claim_lease(&self, cid: &str) -> Option<ClaimRow> {
        self.claims
            .iter()
            .find(|c| c.claim_id == cid && c.kind == K_LEASE)
            .cloned()
    }

    fn claim_exists(&self, cid: &str) -> bool {
        self.claims.iter().any(|c| c.claim_id == cid)
    }

    fn claim_retired(&self, cid: &str) -> bool {
        self.claims
            .iter()
            .any(|c| c.claim_id == cid && c.kind == K_RETIRED)
    }

    fn active_claims(&self, now: i64) -> Vec<ClaimRow> {
        let clock = max_ts(self.last_recorded_at(), now);
        self.claims
            .iter()
            .filter(|c| self.claim_is_active(c, clock))
            .cloned()
            .collect()
    }

    fn claim_is_active(&self, c: &ClaimRow, clock: i64) -> bool {
        c.kind == K_LEASE
            && !self.claim_retired(&c.claim_id)
            && !self.node_retired(&c.node_id)
            && clock < c.expires_at
    }

    fn node_has_active_claim(&self, nid: &str, now: i64) -> bool {
        self.active_claims(now).iter().any(|c| c.node_id == nid)
    }

    fn carries(&self, nid: &str, k: &str) -> bool {
        self.active_nodes()
            .iter()
            .any(|r| r.node_id == nid && r.kind == k)
    }

    fn matches_kinds(&self, all_of: &[String], none_of: &[String], nid: &str) -> bool {
        all_of.iter().all(|k| self.carries(nid, k)) && !none_of.iter().any(|k| self.carries(nid, k))
    }

    fn node_by_id(&self, nid: &str) -> Vec<NodeRow> {
        self.active_nodes()
            .into_iter()
            .filter(|r| r.node_id == nid)
            .collect()
    }

    fn edge_by_id(&self, eid: &str) -> Option<EdgeRow> {
        self.active_edges().into_iter().find(|e| e.edge_id == eid)
    }

    fn lease_on(&self, nid: &str, now: i64) -> Option<ClaimRow> {
        self.active_claims(now)
            .into_iter()
            .find(|c| c.node_id == nid)
    }

    fn nodes_by_kinds(&self, all_of: &[String], none_of: &[String], limit: u64) -> Vec<NodeRow> {
        let matching: Vec<NodeRow> = self
            .active_nodes()
            .into_iter()
            .filter(|r| self.matches_kinds(all_of, none_of, &r.node_id))
            .collect();
        let ids = take_limit(
            distinct_ids(matching.iter().map(|r| r.node_id.clone())),
            limit,
        );
        self.active_nodes()
            .into_iter()
            .filter(|r| ids.iter().any(|id| id == &r.node_id))
            .collect()
    }

    fn unclaimed_nodes(
        &self,
        all_of: &[String],
        none_of: &[String],
        now: i64,
        limit: u64,
    ) -> Vec<NodeRow> {
        let oldest: Vec<String> = self.nodes.iter().rev().map(|n| n.node_id.clone()).collect();
        let unclaimed: Vec<String> = distinct_ids(oldest)
            .into_iter()
            .filter(|nid| self.unclaimed_candidate(nid, all_of, none_of, now))
            .collect();
        take_limit(unclaimed, limit)
            .into_iter()
            .flat_map(|nid| self.node_by_id(&nid))
            .collect()
    }

    fn ready_nodes(
        &self,
        all_of: &[String],
        none_of: &[String],
        depends_on: &[String],
        done_kind: &[String],
        now: i64,
        limit: u64,
    ) -> Vec<NodeRow> {
        if depends_on.is_empty() {
            return self.unclaimed_nodes(all_of, none_of, now, limit);
        }
        let candidates = self.unclaimed_nodes(all_of, none_of, now, DEFAULT_LIMIT);
        let ids = distinct_ids(candidates.iter().map(|r| r.node_id.clone()));
        let ready: Vec<String> = ids
            .into_iter()
            .filter(|nid| !self.node_blocked(nid, depends_on, done_kind))
            .collect();
        take_limit(ready, limit)
            .into_iter()
            .flat_map(|nid| self.node_by_id(&nid))
            .collect()
    }

    fn node_blocked(&self, nid: &str, depends_on: &[String], done_kind: &[String]) -> bool {
        self.active_edges().iter().any(|e| {
            e.src_node_id == nid
                && depends_on.iter().any(|k| k == &e.kind)
                && !done_kind.iter().any(|k| self.carries(&e.dst_node_id, k))
        })
    }

    fn unclaimed_candidate(
        &self,
        nid: &str,
        all_of: &[String],
        none_of: &[String],
        now: i64,
    ) -> bool {
        self.node_active(nid)
            && self.matches_kinds(all_of, none_of, nid)
            && !self.node_has_active_claim(nid, now)
    }

    fn edges_from(&self, nid: &str) -> Vec<EdgeRow> {
        self.active_edges()
            .into_iter()
            .filter(|e| e.src_node_id == nid)
            .collect()
    }

    fn edges_to(&self, nid: &str) -> Vec<EdgeRow> {
        self.active_edges()
            .into_iter()
            .filter(|e| e.dst_node_id == nid)
            .collect()
    }

    fn recorded_at(&self, eid: u64) -> i64 {
        self.events
            .iter()
            .find(|e| e.event_id == eid)
            .map(|e| e.recorded_at)
            .unwrap_or(0)
    }

    fn node_history(&self, nid: &str) -> Vec<(i64, NodeRow)> {
        self.nodes
            .iter()
            .filter(|r| r.node_id == nid)
            .map(|r| (self.recorded_at(r.event_id), r.clone()))
            .collect()
    }

    fn claim_history(&self, nid: &str) -> Vec<(i64, ClaimRow)> {
        self.claims
            .iter()
            .filter(|c| c.node_id == nid)
            .map(|c| (self.recorded_at(c.event_id), c.clone()))
            .collect()
    }

    fn changes_at(&self, eid: u64) -> Vec<Change> {
        let mut changes = Vec::new();
        self.push_vocab_changes(eid, &mut changes);
        self.push_node_changes(eid, &mut changes);
        self.push_edge_changes(eid, &mut changes);
        self.push_claim_changes(eid, &mut changes);
        changes.reverse();
        changes
    }

    fn push_vocab_changes(&self, eid: u64, changes: &mut Vec<Change>) {
        for row in self.vocab.iter().filter(|r| r.event_id == eid) {
            changes.push(Change::Vocab(row.clone()));
        }
    }

    fn push_node_changes(&self, eid: u64, changes: &mut Vec<Change>) {
        for row in self.nodes.iter().filter(|r| r.event_id == eid) {
            changes.push(Change::Node(row.clone()));
        }
    }

    fn push_edge_changes(&self, eid: u64, changes: &mut Vec<Change>) {
        for row in self.edges.iter().filter(|r| r.event_id == eid) {
            changes.push(Change::Edge(row.clone()));
        }
    }

    fn push_claim_changes(&self, eid: u64, changes: &mut Vec<Change>) {
        for row in self.claims.iter().filter(|r| r.event_id == eid) {
            changes.push(Change::Claim(row.clone()));
        }
    }

    fn events_after(&self, after: u64, limit: u64) -> Vec<(i64, Change)> {
        let selected = take_limit(
            self.events
                .iter()
                .rev()
                .filter(|e| after < e.event_id)
                .cloned()
                .collect(),
            limit,
        );
        selected
            .into_iter()
            .flat_map(|e| {
                self.changes_at(e.event_id)
                    .into_iter()
                    .map(move |c| (e.recorded_at, c))
            })
            .collect()
    }
}

fn distinct_ids(ids: impl IntoIterator<Item = String>) -> Vec<String> {
    let mut out = Vec::new();
    for id in ids {
        if !out.iter().any(|seen| seen == &id) {
            out.push(id);
        }
    }
    out
}

fn next_event(s: &CoreState, now: i64) -> EventRow {
    EventRow {
        event_id: s.last_event_id() + 1,
        recorded_at: max_ts(s.last_recorded_at(), now),
    }
}

fn invariant(msg: &str) -> CoreError {
    CoreError::Invariant(msg.to_string())
}

fn conflict(msg: &str) -> CoreError {
    CoreError::Conflict(msg.to_string())
}

fn not_found(msg: &str) -> CoreError {
    CoreError::NotFound(msg.to_string())
}

fn step(s: &CoreState, now: i64, op: WriteOp) -> Result<(u64, CoreState), CoreError> {
    let ev = next_event(s, now);
    match op {
        WriteOp::AddKind(k) => step_add_kind(s, ev, k),
        WriteOp::RetireKind(k) => step_retire_kind(s, ev, k),
        WriteOp::RecordNode(nid, k, val) => step_record_node(s, ev, nid, k, val),
        WriteOp::RecordEdge(eid, src, dst, k) => step_record_edge(s, ev, eid, src, dst, k),
        WriteOp::AcquireClaim(nid, holder, exp, cid) => {
            step_acquire_claim(s, ev, nid, holder, exp, cid)
        }
        WriteOp::RetireClaim(cid) => step_retire_claim(s, ev, cid),
        WriteOp::TransferClaim(old, holder, exp, new_cid) => {
            step_transfer_claim(s, ev, old, holder, exp, new_cid)
        }
    }
}

fn step_add_kind(s: &CoreState, ev: EventRow, k: String) -> Result<(u64, CoreState), CoreError> {
    if is_reserved(&k) {
        return Err(invariant("INVARIANT: kind name is reserved"));
    }
    if s.kind_retired(&k) {
        return Err(invariant("INVARIANT: cannot re-add retired kind"));
    }
    if s.kind_exists(&k) {
        return Err(invariant("INVARIANT: kind already exists"));
    }
    Ok(commit_vocab(s, ev, k, VocabAction::Add))
}

fn step_retire_kind(s: &CoreState, ev: EventRow, k: String) -> Result<(u64, CoreState), CoreError> {
    if is_seed_kind(&k) {
        return Err(invariant("INVARIANT: seed kind is permanently locked"));
    }
    if !s.kind_exists(&k) {
        return Err(not_found("NOT_FOUND: unknown kind"));
    }
    if s.kind_retired(&k) {
        return Err(invariant("INVARIANT: kind already retired"));
    }
    Ok(commit_vocab(s, ev, k, VocabAction::Retire))
}

fn commit_vocab(
    s: &CoreState,
    ev: EventRow,
    kind: String,
    action: VocabAction,
) -> (u64, CoreState) {
    let row = VocabRow {
        event_id: ev.event_id,
        kind,
        action,
        version: s.vocab_version() + 1,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.vocab = prepend(row, next.vocab);
    (ev.event_id, next)
}

fn step_record_node(
    s: &CoreState,
    ev: EventRow,
    nid: String,
    k: String,
    val: Option<String>,
) -> Result<(u64, CoreState), CoreError> {
    check_record_node(s, &nid, &k, &val)?;
    let row = NodeRow {
        event_id: ev.event_id,
        node_id: nid,
        kind: k,
        value: val,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.nodes = prepend(row, next.nodes);
    Ok((ev.event_id, next))
}

fn check_record_node(
    s: &CoreState,
    nid: &str,
    k: &str,
    val: &Option<String>,
) -> Result<(), CoreError> {
    if !s.kind_active(k) {
        return Err(invariant("INVARIANT: kind unknown or retired"));
    }
    if k == K_LEASE {
        return Err(invariant(
            "INVARIANT: flygraph:lease cannot label a node or an edge",
        ));
    }
    if s.node_retired(nid) {
        return Err(invariant("INVARIANT: node is permanently retired"));
    }
    check_retire_node(s, nid, k, val)
}

fn check_retire_node(
    s: &CoreState,
    nid: &str,
    k: &str,
    val: &Option<String>,
) -> Result<(), CoreError> {
    if k == K_RETIRED && !s.node_exists(nid) {
        return Err(not_found("NOT_FOUND: cannot retire unknown node"));
    }
    if k == K_RETIRED && val.is_some() {
        return Err(invariant("INVARIANT: node retirement value must be None"));
    }
    Ok(())
}

fn step_record_edge(
    s: &CoreState,
    ev: EventRow,
    eid: String,
    src: String,
    dst: String,
    k: String,
) -> Result<(u64, CoreState), CoreError> {
    check_record_edge(s, &eid, &src, &dst, &k)?;
    let row = EdgeRow {
        event_id: ev.event_id,
        edge_id: eid,
        src_node_id: src,
        dst_node_id: dst,
        kind: k,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.edges = prepend(row, next.edges);
    Ok((ev.event_id, next))
}

fn check_record_edge(
    s: &CoreState,
    eid: &str,
    src: &str,
    dst: &str,
    k: &str,
) -> Result<(), CoreError> {
    check_edge_kind(s, k)?;
    check_edge_retired(s, eid)?;
    check_edge_endpoints(s, src, dst)?;
    check_edge_identity(s, eid, src, dst, k)
}

fn check_edge_kind(s: &CoreState, k: &str) -> Result<(), CoreError> {
    if !s.kind_active(k) {
        return Err(invariant("INVARIANT: kind unknown or retired"));
    }
    if k == K_LEASE {
        return Err(invariant(
            "INVARIANT: flygraph:lease cannot label a node or an edge",
        ));
    }
    Ok(())
}

fn check_edge_retired(s: &CoreState, eid: &str) -> Result<(), CoreError> {
    if s.edge_retired(eid) {
        return Err(invariant("INVARIANT: edge is permanently retired"));
    }
    Ok(())
}

fn check_edge_endpoints(s: &CoreState, src: &str, dst: &str) -> Result<(), CoreError> {
    if !s.node_exists(src) || !s.node_exists(dst) {
        return Err(not_found("NOT_FOUND: edge endpoint node does not exist"));
    }
    if s.node_retired(src) || s.node_retired(dst) {
        return Err(invariant("INVARIANT: edge endpoint node is retired"));
    }
    Ok(())
}

fn check_edge_identity(
    s: &CoreState,
    eid: &str,
    src: &str,
    dst: &str,
    k: &str,
) -> Result<(), CoreError> {
    if s.edge_endpoints_mismatch(eid, src, dst) {
        return Err(invariant("INVARIANT: edge endpoints are immutable"));
    }
    if k == K_RETIRED && !s.edge_exists(eid) {
        return Err(not_found("NOT_FOUND: cannot retire unknown edge"));
    }
    Ok(())
}

fn step_acquire_claim(
    s: &CoreState,
    ev: EventRow,
    nid: String,
    holder: String,
    exp: i64,
    cid: String,
) -> Result<(u64, CoreState), CoreError> {
    check_acquire_claim(s, &ev, &nid, exp, &cid)?;
    let row = ClaimRow {
        event_id: ev.event_id,
        claim_id: cid,
        node_id: nid,
        holder,
        kind: K_LEASE.to_string(),
        expires_at: exp,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.claims = prepend(row, next.claims);
    Ok((ev.event_id, next))
}

fn check_acquire_claim(
    s: &CoreState,
    ev: &EventRow,
    nid: &str,
    exp: i64,
    cid: &str,
) -> Result<(), CoreError> {
    if !s.node_exists(nid) {
        return Err(not_found("NOT_FOUND: claim target node does not exist"));
    }
    if s.node_retired(nid) {
        return Err(invariant("INVARIANT: cannot claim retired node"));
    }
    if s.claim_exists(cid) {
        return Err(invariant("INVARIANT: claim_id must be fresh"));
    }
    check_acquire_expiry(s, ev, nid, exp)
}

fn check_acquire_expiry(
    s: &CoreState,
    ev: &EventRow,
    nid: &str,
    exp: i64,
) -> Result<(), CoreError> {
    if exp <= ev.recorded_at {
        return Err(invariant("INVARIANT: expires_at must be > recorded_at"));
    }
    if s.node_has_active_claim(nid, ev.recorded_at) {
        return Err(conflict("CONFLICT: node already holds an active lease"));
    }
    Ok(())
}

fn step_retire_claim(
    s: &CoreState,
    ev: EventRow,
    cid: String,
) -> Result<(u64, CoreState), CoreError> {
    let old = s
        .claim_lease(&cid)
        .ok_or_else(|| not_found("NOT_FOUND: unknown claim_id"))?;
    if s.claim_retired(&cid) {
        return Err(invariant("INVARIANT: claim already retired"));
    }
    Ok(commit_retire_claim(s, ev, old))
}

fn commit_retire_claim(s: &CoreState, ev: EventRow, old: ClaimRow) -> (u64, CoreState) {
    let row = ClaimRow {
        event_id: ev.event_id,
        claim_id: old.claim_id,
        node_id: old.node_id,
        holder: old.holder,
        kind: K_RETIRED.to_string(),
        expires_at: old.expires_at,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.claims = prepend(row, next.claims);
    (ev.event_id, next)
}

fn step_transfer_claim(
    s: &CoreState,
    ev: EventRow,
    old_cid: String,
    new_holder: String,
    new_exp: i64,
    new_cid: String,
) -> Result<(u64, CoreState), CoreError> {
    let old = s
        .claim_lease(&old_cid)
        .ok_or_else(|| not_found("NOT_FOUND: unknown claim_id"))?;
    check_transfer_claim(s, &ev, &old, &old_cid, new_exp, &new_cid)?;
    Ok(commit_transfer_claim(
        s, ev, old, new_holder, new_exp, new_cid,
    ))
}

fn check_transfer_claim(
    s: &CoreState,
    ev: &EventRow,
    old: &ClaimRow,
    old_cid: &str,
    new_exp: i64,
    new_cid: &str,
) -> Result<(), CoreError> {
    if s.claim_retired(old_cid) {
        return Err(invariant("INVARIANT: claim already retired"));
    }
    if s.node_retired(&old.node_id) {
        return Err(invariant("INVARIANT: target node is retired"));
    }
    if ev.recorded_at >= old.expires_at {
        return Err(conflict("CONFLICT: old claim expired at recorded_at"));
    }
    check_transfer_fresh(s, ev, old_cid, new_exp, new_cid)
}

fn check_transfer_fresh(
    s: &CoreState,
    ev: &EventRow,
    old_cid: &str,
    new_exp: i64,
    new_cid: &str,
) -> Result<(), CoreError> {
    if s.claim_exists(new_cid) || new_cid == old_cid {
        return Err(invariant("INVARIANT: new_claim_id must be fresh"));
    }
    if new_exp <= ev.recorded_at {
        return Err(invariant("INVARIANT: new_expires_at must be > recorded_at"));
    }
    Ok(())
}

fn commit_transfer_claim(
    s: &CoreState,
    ev: EventRow,
    old: ClaimRow,
    new_holder: String,
    new_exp: i64,
    new_cid: String,
) -> (u64, CoreState) {
    let retire_row = ClaimRow {
        event_id: ev.event_id,
        claim_id: old.claim_id,
        node_id: old.node_id.clone(),
        holder: old.holder,
        kind: K_RETIRED.to_string(),
        expires_at: old.expires_at,
    };
    let acquire_row = ClaimRow {
        event_id: ev.event_id,
        claim_id: new_cid,
        node_id: old.node_id,
        holder: new_holder,
        kind: K_LEASE.to_string(),
        expires_at: new_exp,
    };
    let mut next = s.clone();
    next.events = prepend(ev.clone(), next.events);
    next.claims = prepend(retire_row, next.claims);
    next.claims = prepend(acquire_row, next.claims);
    (ev.event_id, next)
}

fn is_ascii_digit(c: char) -> bool {
    c.is_ascii_digit()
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
    if is_ascii_digit(c) {
        *last_was_digit = true;
        return true;
    }
    false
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

fn fold_nat_digit(n: u128, c: char) -> Option<u128> {
    if c == '_' {
        return Some(n);
    }
    let digit = u128::from(c as u8 - b'0');
    n.checked_mul(10)?.checked_add(digit)
}

fn parse_lean_i64(s: &str) -> Option<i64> {
    let n = lean_to_int(s)?;
    i64_from_i128(n)
}

fn lean_to_int(s: &str) -> Option<i128> {
    if let Some(rest) = s.strip_prefix('-') {
        let mag = i128::try_from(lean_to_nat(rest)?).ok()?;
        Some(-mag)
    } else {
        i128::try_from(lean_to_nat(s)?).ok()
    }
}

fn i64_from_i128(n: i128) -> Option<i64> {
    i64::try_from(n).ok()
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

fn checked_add_i64(a: i64, b: i64) -> Option<i64> {
    a.checked_add(b)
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

fn is_hex_char(c: char) -> bool {
    c.is_ascii_hexdigit()
}

fn is_uuid(s: &str) -> bool {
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

fn lower_hex_char(c: char) -> char {
    if ('A'..='F').contains(&c) {
        ((c as u8) + 32) as char
    } else {
        c
    }
}

fn normalize_uuid(s: &str) -> String {
    s.chars().map(lower_hex_char).collect()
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

fn set_once<T>(cur: &Option<T>, v: T) -> Option<Option<T>> {
    match cur {
        None => Some(Some(v)),
        Some(_) => None,
    }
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

fn no_command_flags(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && no_edge_claim_event_flags(raw)
        && no_extra_flags(raw)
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

fn no_edge_claim_event_flags(raw: &RawFlags) -> bool {
    raw.from_node.is_none()
        && raw.to_node.is_none()
        && raw.expires_at.is_none()
        && raw.ttl.is_none()
        && raw.claim_id.is_none()
        && raw.after.is_none()
}

fn expiry_of(raw: &RawFlags) -> Option<ExpirySpec> {
    match (&raw.expires_at, &raw.ttl) {
        (Some(t), None) => Some(ExpirySpec::ExpiresAt(*t)),
        (None, Some(d)) => Some(ExpirySpec::Ttl(*d)),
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
    match action {
        "record" => parse_node_record(pos, &raw),
        "retire" => parse_node_simple(pos, &raw, CliCmd::NodeRetire),
        "get" => parse_node_get(pos, &raw),
        "list" => parse_node_filter(pos, &raw, CliCmd::NodeList),
        "unclaimed" => parse_node_filter(pos, &raw, CliCmd::NodeUnclaimed),
        "ready" => parse_node_ready(pos, &raw),
        "history" => parse_node_simple(pos, &raw, CliCmd::NodeHistory),
        _ => None,
    }
}

fn parse_node_record(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [nid, k] = pos else {
        return None;
    };
    if !node_record_flags_ok(raw) {
        return None;
    }
    Some(CliCmd::NodeRecord(
        nid.clone(),
        k.clone(),
        raw.value.clone(),
        utility_of(raw),
    ))
}

fn node_record_flags_ok(raw: &RawFlags) -> bool {
    raw.all_of.is_empty()
        && raw.none_of.is_empty()
        && raw.limit.is_none()
        && no_edge_claim_event_flags(raw)
        && no_extra_flags(raw)
}

fn parse_node_get(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [nid] = pos else {
        return None;
    };
    if !no_view_command_flags(raw) {
        return None;
    }
    Some(CliCmd::NodeGet(nid.clone(), utility_of(raw)))
}

fn parse_node_ready(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !node_ready_flags_ok(raw) {
        return None;
    }
    Some(CliCmd::NodeReady(
        raw.all_of.clone(),
        raw.none_of.clone(),
        raw.depends_on.clone(),
        raw.done_kind.clone(),
        raw.limit.unwrap_or(DEFAULT_LIMIT),
        utility_of(raw),
    ))
}

fn node_ready_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none() && no_edge_claim_event_flags(raw)
}

fn parse_node_simple(
    pos: &[String],
    raw: &RawFlags,
    ctor: fn(String, UtilityFlags) -> CliCmd,
) -> Option<CliCmd> {
    let [nid] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(ctor(nid.clone(), utility_of(raw)))
}

fn parse_node_filter(
    pos: &[String],
    raw: &RawFlags,
    ctor: fn(Vec<String>, Vec<String>, u64, UtilityFlags) -> CliCmd,
) -> Option<CliCmd> {
    if !pos.is_empty() || !node_filter_flags_ok(raw) {
        return None;
    }
    Some(ctor(
        raw.all_of.clone(),
        raw.none_of.clone(),
        raw.limit.unwrap_or(DEFAULT_LIMIT),
        utility_of(raw),
    ))
}

fn node_filter_flags_ok(raw: &RawFlags) -> bool {
    raw.value.is_none()
        && no_edge_claim_event_flags(raw)
        && raw.depends_on.is_empty()
        && raw.done_kind.is_empty()
}

fn parse_edge(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    match action {
        "record" => parse_edge_record(pos, &raw),
        "retire" => parse_edge_retire(pos, &raw),
        "get" => parse_edge_get(pos, &raw),
        "list" => parse_edge_list(pos, &raw),
        _ => None,
    }
}

fn parse_edge_record(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [eid, src, dst, k] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeRecord(
        eid.clone(),
        src.clone(),
        dst.clone(),
        k.clone(),
        utility_of(raw),
    ))
}

fn parse_edge_retire(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [eid, src, dst] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeRetire(
        eid.clone(),
        src.clone(),
        dst.clone(),
        utility_of(raw),
    ))
}

fn parse_edge_get(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [eid] = pos else {
        return None;
    };
    if !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::EdgeGet(eid.clone(), utility_of(raw)))
}

fn parse_edge_list(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !edge_list_flags_ok(raw) {
        return None;
    }
    let dir = edge_dir(raw)?;
    Some(CliCmd::EdgeList(dir, utility_of(raw)))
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

fn edge_dir(raw: &RawFlags) -> Option<EdgeDir> {
    match (&raw.from_node, &raw.to_node) {
        (None, None) => Some(EdgeDir::All),
        (Some(nid), None) => Some(EdgeDir::FromNode(nid.clone())),
        (None, Some(nid)) => Some(EdgeDir::ToNode(nid.clone())),
        (Some(_), Some(_)) => None,
    }
}

fn parse_claim(action: &str, pos: &[String], flags: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let raw = parse_flag_list_from(flags, raw0)?;
    match action {
        "acquire" => parse_claim_acquire(pos, &raw),
        "retire" => parse_claim_retire(pos, &raw),
        "transfer" => parse_claim_transfer(pos, &raw),
        "list" => parse_claim_list(pos, &raw),
        "get" => parse_claim_node(pos, &raw, CliCmd::ClaimGet),
        "history" => parse_claim_node(pos, &raw, CliCmd::ClaimHistory),
        _ => None,
    }
}

fn parse_claim_acquire(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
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
        utility_of(raw),
    ))
}

fn parse_claim_retire(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    let [cid] = pos else {
        return None;
    };
    if !is_uuid(cid) || !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::ClaimRetire(normalize_uuid(cid), utility_of(raw)))
}

fn parse_claim_transfer(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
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
        utility_of(raw),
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

fn parse_claim_list(pos: &[String], raw: &RawFlags) -> Option<CliCmd> {
    if !pos.is_empty() || !no_command_flags(raw) {
        return None;
    }
    Some(CliCmd::ClaimList(utility_of(raw)))
}

fn parse_claim_node(
    pos: &[String],
    raw: &RawFlags,
    ctor: fn(String, UtilityFlags) -> CliCmd,
) -> Option<CliCmd> {
    parse_node_simple(pos, raw, ctor)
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

fn parse_command(space: &str, action: &str, rest: &[String], raw0: RawFlags) -> Option<CliCmd> {
    let (pos, flags) = take_positionals(rest);
    let cmd = parsed_for(space, action, &pos, &flags, raw0)?;
    if cmd.space_name() == space && cmd.action_name() == action {
        Some(cmd)
    } else {
        None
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

fn parse_args_ok(argv: &[String]) -> Option<Parsed> {
    if let Some(topic) = parse_help(argv) {
        return Some(Parsed::Help(topic));
    }
    if argv == ["--version"] || argv == ["-V"] {
        return Some(Parsed::Version);
    }
    parse_main(argv)
}

#[derive(Clone, Debug, Eq, PartialEq)]
enum UsageReason {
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

fn usage_message(reason: &UsageReason) -> String {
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

fn parse_args(argv: &[String]) -> Result<Parsed, UsageReason> {
    match parse_args_ok(argv) {
        Some(parsed) => Ok(parsed),
        None => Err(diagnose_usage(argv)),
    }
}

impl CliCmd {
    fn utility(&self) -> &UtilityFlags {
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

    fn space_name(&self) -> &'static str {
        match self {
            Self::StoreInit(_) | Self::StoreClock(_) => "store",
            Self::VocabList(_) | Self::VocabAdd(_, _) | Self::VocabRetire(_, _) => "vocab",
            Self::NodeRecord(_, _, _, _)
            | Self::NodeRetire(_, _)
            | Self::NodeGet(_, _)
            | Self::NodeList(_, _, _, _)
            | Self::NodeUnclaimed(_, _, _, _)
            | Self::NodeReady(_, _, _, _, _, _)
            | Self::NodeHistory(_, _) => "node",
            Self::EdgeRecord(_, _, _, _, _)
            | Self::EdgeRetire(_, _, _, _)
            | Self::EdgeGet(_, _)
            | Self::EdgeList(_, _) => "edge",
            Self::ClaimAcquire(_, _, _, _, _)
            | Self::ClaimRetire(_, _)
            | Self::ClaimTransfer(_, _, _, _, _)
            | Self::ClaimList(_)
            | Self::ClaimGet(_, _)
            | Self::ClaimHistory(_, _) => "claim",
            Self::EventList(_, _, _) => "event",
        }
    }

    fn action_name(&self) -> &'static str {
        match self {
            Self::StoreInit(_) => "init",
            Self::StoreClock(_) => "clock",
            Self::VocabList(_) | Self::NodeList(_, _, _, _) | Self::EdgeList(_, _) => "list",
            Self::ClaimList(_) | Self::EventList(_, _, _) => "list",
            Self::VocabAdd(_, _) => "add",
            Self::VocabRetire(_, _)
            | Self::NodeRetire(_, _)
            | Self::EdgeRetire(_, _, _, _)
            | Self::ClaimRetire(_, _) => "retire",
            Self::NodeRecord(_, _, _, _) | Self::EdgeRecord(_, _, _, _, _) => "record",
            Self::NodeGet(_, _) | Self::EdgeGet(_, _) | Self::ClaimGet(_, _) => "get",
            Self::NodeUnclaimed(_, _, _, _) => "unclaimed",
            Self::NodeReady(_, _, _, _, _, _) => "ready",
            Self::NodeHistory(_, _) | Self::ClaimHistory(_, _) => "history",
            Self::ClaimAcquire(_, _, _, _, _) => "acquire",
            Self::ClaimTransfer(_, _, _, _, _) => "transfer",
        }
    }

    fn is_read(&self) -> bool {
        matches!(
            self,
            Self::StoreClock(_)
                | Self::VocabList(_)
                | Self::NodeGet(_, _)
                | Self::NodeList(_, _, _, _)
                | Self::NodeUnclaimed(_, _, _, _)
                | Self::NodeReady(_, _, _, _, _, _)
                | Self::NodeHistory(_, _)
                | Self::EdgeGet(_, _)
                | Self::EdgeList(_, _)
                | Self::ClaimList(_)
                | Self::ClaimGet(_, _)
                | Self::ClaimHistory(_, _)
                | Self::EventList(_, _, _)
        )
    }

    fn write_op(&self, claim_id: &str, expires_at: i64) -> Option<WriteOp> {
        match self {
            Self::VocabAdd(k, _) => Some(WriteOp::AddKind(k.clone())),
            Self::VocabRetire(k, _) => Some(WriteOp::RetireKind(k.clone())),
            Self::NodeRecord(nid, k, val, _) => {
                Some(WriteOp::RecordNode(nid.clone(), k.clone(), val.clone()))
            }
            Self::NodeRetire(nid, _) => Some(WriteOp::RecordNode(
                nid.clone(),
                K_RETIRED.to_string(),
                None,
            )),
            Self::EdgeRecord(eid, src, dst, k, _) => Some(WriteOp::RecordEdge(
                eid.clone(),
                src.clone(),
                dst.clone(),
                k.clone(),
            )),
            Self::EdgeRetire(eid, src, dst, _) => Some(WriteOp::RecordEdge(
                eid.clone(),
                src.clone(),
                dst.clone(),
                K_RETIRED.to_string(),
            )),
            Self::ClaimAcquire(nid, holder, _, cid, _) => Some(WriteOp::AcquireClaim(
                nid.clone(),
                holder.clone(),
                expires_at,
                cid.clone().unwrap_or_else(|| normalize_uuid(claim_id)),
            )),
            Self::ClaimRetire(cid, _) => Some(WriteOp::RetireClaim(cid.clone())),
            Self::ClaimTransfer(old, holder, _, cid, _) => Some(WriteOp::TransferClaim(
                old.clone(),
                holder.clone(),
                expires_at,
                cid.clone().unwrap_or_else(|| normalize_uuid(claim_id)),
            )),
            _ => None,
        }
    }
}

fn resolve_target(env: &CliEnv, u: &UtilityFlags) -> String {
    if let Some(path) = &u.db {
        return path.clone();
    }
    if let Some(path) = &env.env_db {
        return path.clone();
    }
    DEFAULT_DB_PATH.to_string()
}

fn resolve_now(env: &CliEnv, u: &UtilityFlags) -> i64 {
    u.now.unwrap_or(env.sys_clock)
}

fn resolve_expiry(now: i64, spec: &ExpirySpec) -> Option<i64> {
    match spec {
        ExpirySpec::ExpiresAt(t) => Some(*t),
        ExpirySpec::Ttl(d) => checked_add_i64(now, *d),
    }
}

fn hex_nibble(n: u32) -> char {
    const DIGITS: &[u8; 16] = b"0123456789abcdef";
    DIGITS.get(n as usize).copied().unwrap_or(b'0') as char
}

fn json_escape_char(c: char) -> String {
    match c {
        '"' => "\\\"".to_string(),
        '\\' => "\\\\".to_string(),
        '\u{0008}' => "\\b".to_string(),
        '\u{000c}' => "\\f".to_string(),
        '\n' => "\\n".to_string(),
        '\r' => "\\r".to_string(),
        '\t' => "\\t".to_string(),
        other if (other as u32) < 32 => json_u00(other as u32),
        other => other.to_string(),
    }
}

fn json_u00(n: u32) -> String {
    format!("\\u00{}{}", hex_nibble(n / 16), hex_nibble(n % 16))
}

fn json_escape(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        out.push_str(&json_escape_char(c));
    }
    out.push('"');
    out
}

fn json_opt_string(v: &Option<String>) -> String {
    match v {
        Some(s) => json_escape(s),
        None => "null".to_string(),
    }
}

fn render_value_text(v: &Option<String>) -> String {
    match v {
        Some(s) => s.clone(),
        None => "-".to_string(),
    }
}

fn render_node_text(r: &NodeRow) -> String {
    format!(
        "{} {} {} {}",
        r.event_id,
        r.node_id,
        r.kind,
        render_value_text(&r.value)
    )
}

fn render_edge_text(r: &EdgeRow) -> String {
    format!(
        "{} {} {} {} {}",
        r.event_id, r.edge_id, r.src_node_id, r.dst_node_id, r.kind
    )
}

fn render_claim_text(r: &ClaimRow) -> String {
    format!(
        "{} {} {} {} {} {}",
        r.event_id, r.claim_id, r.node_id, r.holder, r.kind, r.expires_at
    )
}

fn vocab_action_text(action: &VocabAction) -> &'static str {
    match action {
        VocabAction::Add => "add",
        VocabAction::Retire => "retire",
    }
}

fn render_change_text(c: &Change) -> String {
    match c {
        Change::Vocab(r) => format!(
            "vocab {} {} {} {}",
            r.event_id,
            r.kind,
            vocab_action_text(&r.action),
            r.version
        ),
        Change::Node(r) => format!("node {}", render_node_text(r)),
        Change::Edge(r) => format!("edge {}", render_edge_text(r)),
        Change::Claim(r) => format!("claim {}", render_claim_text(r)),
    }
}

fn render_node_json(r: &NodeRow) -> String {
    format!(
        "{{\"event_id\":{},\"node_id\":{},\"kind\":{},\"value\":{}}}",
        r.event_id,
        json_escape(&r.node_id),
        json_escape(&r.kind),
        json_opt_string(&r.value)
    )
}

fn render_edge_json(r: &EdgeRow) -> String {
    format!(
        "{{\"event_id\":{},\"edge_id\":{},\"src_node_id\":{},\"dst_node_id\":{},\"kind\":{}}}",
        r.event_id,
        json_escape(&r.edge_id),
        json_escape(&r.src_node_id),
        json_escape(&r.dst_node_id),
        json_escape(&r.kind)
    )
}

fn render_claim_json(r: &ClaimRow) -> String {
    format!(
        "{{\"event_id\":{},\"claim_id\":{},\"node_id\":{},\"holder\":{},\"kind\":{},\"expires_at\":{}}}",
        r.event_id,
        json_escape(&r.claim_id),
        json_escape(&r.node_id),
        json_escape(&r.holder),
        json_escape(&r.kind),
        r.expires_at
    )
}

fn render_change_json(c: &Change) -> String {
    match c {
        Change::Vocab(r) => render_vocab_change_json(r),
        Change::Node(r) => render_node_change_json(r),
        Change::Edge(r) => render_edge_change_json(r),
        Change::Claim(r) => render_claim_change_json(r),
    }
}

fn render_vocab_change_json(r: &VocabRow) -> String {
    format!(
        "{{\"type\":\"vocab\",\"event_id\":{},\"kind\":{},\"action\":{},\"version\":{}}}",
        r.event_id,
        json_escape(&r.kind),
        json_escape(vocab_action_text(&r.action)),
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
        json_escape(&r.claim_id),
        json_escape(&r.node_id),
        json_escape(&r.holder),
        json_escape(&r.kind),
        r.expires_at
    )
}

fn join_lines(xs: &[String]) -> String {
    xs.join("\n")
}

fn json_array(xs: &[String]) -> String {
    format!("[{}]", xs.join(","))
}

fn format_lines(fmt: OutputFormat, text: &[String], json: &[String]) -> String {
    match fmt {
        OutputFormat::Text => join_lines(text),
        OutputFormat::Json => json_array(json),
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

fn help_text(topic: &HelpTopic) -> String {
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

fn requested_format(argv: &[String]) -> OutputFormat {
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

fn error_kind(code: ExitCode) -> &'static str {
    match code {
        ExitCode::Ok => "OK",
        ExitCode::UsageError => "USAGE",
        ExitCode::NotFound => "NOT_FOUND",
        ExitCode::Conflict => "CONFLICT",
        ExitCode::InvariantViolation => "INVARIANT",
        ExitCode::StorageError => "STORAGE",
    }
}

fn strip_kind_prefix(code: ExitCode, msg: &str) -> String {
    let prefix = format!("{}: ", error_kind(code));
    msg.strip_prefix(&prefix).unwrap_or(msg).to_string()
}

fn render_error(fmt: OutputFormat, code: ExitCode, msg: &str) -> String {
    match fmt {
        OutputFormat::Text => msg.to_string(),
        OutputFormat::Json => format!(
            "{{\"code\":{},\"exit_code\":{},\"message\":{}}}",
            json_escape(error_kind(code)),
            code as u8,
            json_escape(&strip_kind_prefix(code, msg))
        ),
    }
}

fn terminate(s: String) -> String {
    if s.is_empty() { s } else { s + "\n" }
}

fn render_write_ok(fmt: OutputFormat, eid: u64) -> String {
    match fmt {
        OutputFormat::Text => eid.to_string(),
        OutputFormat::Json => format!("{{\"event_id\":{eid}}}"),
    }
}

fn render_claim_write_ok(fmt: OutputFormat, eid: u64, claim_id: &str) -> String {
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

fn render_init_ok(fmt: OutputFormat, path: &str) -> String {
    match fmt {
        OutputFormat::Text => path.to_string(),
        OutputFormat::Json => format!("{{\"path\":{}}}", json_escape(path)),
    }
}

fn exec_read(s: &CoreState, now: i64, cmd: &CliCmd) -> String {
    match cmd {
        CliCmd::StoreClock(u) => render_store_clock(s, u.format),
        CliCmd::VocabList(u) => render_vocab_list(s, u.format),
        CliCmd::NodeGet(nid, u) => render_node_rows(s.node_by_id(nid), u.format, u.view),
        CliCmd::NodeList(all_of, none_of, limit, u) => {
            render_node_rows(node_list_rows(s, all_of, none_of, *limit), u.format, u.view)
        }
        CliCmd::NodeUnclaimed(all_of, none_of, limit, u) => render_node_rows(
            s.unclaimed_nodes(all_of, none_of, now, *limit),
            u.format,
            u.view,
        ),
        CliCmd::NodeReady(all_of, none_of, depends_on, done_kind, limit, u) => render_node_rows(
            s.ready_nodes(all_of, none_of, depends_on, done_kind, now, *limit),
            u.format,
            u.view,
        ),
        CliCmd::NodeHistory(nid, u) => render_node_history(s, nid, u.format),
        CliCmd::EdgeGet(eid, u) => render_edge_get(s, eid, u.format),
        CliCmd::EdgeList(dir, u) => render_edge_rows(edge_list_rows(s, dir), u.format),
        CliCmd::ClaimList(u) => render_claim_rows(s.active_claims(now), u.format),
        CliCmd::ClaimGet(nid, u) => render_claim_get(s, nid, now, u.format),
        CliCmd::ClaimHistory(nid, u) => render_claim_history(s, nid, u.format),
        CliCmd::EventList(after, limit, u) => render_event_list(s, *after, *limit, u.format),
        _ => String::new(),
    }
}

fn render_store_clock(s: &CoreState, fmt: OutputFormat) -> String {
    match fmt {
        OutputFormat::Text => s.last_recorded_at().to_string(),
        OutputFormat::Json => format!("{{\"last_recorded_at\":{}}}", s.last_recorded_at()),
    }
}

fn render_vocab_list(s: &CoreState, fmt: OutputFormat) -> String {
    match fmt {
        OutputFormat::Text => {
            let mut lines = vec![s.vocab_version().to_string()];
            lines.extend(s.active_vocabulary());
            join_lines(&lines)
        }
        OutputFormat::Json => {
            let kinds: Vec<String> = s
                .active_vocabulary()
                .iter()
                .map(|k| json_escape(k))
                .collect();
            format!(
                "{{\"version\":{},\"kinds\":{}}}",
                s.vocab_version(),
                json_array(&kinds)
            )
        }
    }
}

fn node_list_rows(
    s: &CoreState,
    all_of: &[String],
    none_of: &[String],
    limit: u64,
) -> Vec<NodeRow> {
    if all_of.is_empty() && none_of.is_empty() && limit == DEFAULT_LIMIT {
        s.active_nodes()
    } else {
        s.nodes_by_kinds(all_of, none_of, limit)
    }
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
    let mut groups: Vec<(String, Vec<NodeRow>)> = Vec::new();
    let mut ids = Vec::new();
    for row in rows {
        if !ids.iter().any(|id| id == &row.node_id) {
            ids.push(row.node_id.clone());
        }
    }
    for nid in ids {
        let grouped: Vec<NodeRow> = rows.iter().filter(|r| r.node_id == nid).cloned().collect();
        groups.push((nid, grouped));
    }
    groups
}

fn render_node_group_json(group: &(String, Vec<NodeRow>)) -> String {
    let kinds: Vec<String> = group.1.iter().map(render_kind_json).collect();
    format!(
        "{{\"node_id\":{},\"kinds\":{}}}",
        json_escape(&group.0),
        json_array(&kinds)
    )
}

fn render_node_rows(rows: Vec<NodeRow>, fmt: OutputFormat, view: NodeView) -> String {
    let text: Vec<String> = rows.iter().map(render_node_text).collect();
    let json: Vec<String> = match (fmt, view) {
        (OutputFormat::Json, NodeView::Nodes) => group_node_rows(&rows)
            .iter()
            .map(render_node_group_json)
            .collect(),
        _ => rows.iter().map(render_node_json).collect(),
    };
    format_lines(fmt, &text, &json)
}

fn render_node_history(s: &CoreState, nid: &str, fmt: OutputFormat) -> String {
    let rows = s.node_history(nid);
    let text: Vec<String> = rows
        .iter()
        .map(|(t, r)| format!("{t} {}", render_node_text(r)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|(t, r)| format!("{{\"recorded_at\":{},\"row\":{}}}", t, render_node_json(r)))
        .collect();
    format_lines(fmt, &text, &json)
}

fn render_edge_get(s: &CoreState, eid: &str, fmt: OutputFormat) -> String {
    match (s.edge_by_id(eid), fmt) {
        (Some(r), OutputFormat::Text) => render_edge_text(&r),
        (None, OutputFormat::Text) => String::new(),
        (Some(r), OutputFormat::Json) => render_edge_json(&r),
        (None, OutputFormat::Json) => "null".to_string(),
    }
}

fn edge_list_rows(s: &CoreState, dir: &EdgeDir) -> Vec<EdgeRow> {
    match dir {
        EdgeDir::All => s.active_edges(),
        EdgeDir::FromNode(nid) => s.edges_from(nid),
        EdgeDir::ToNode(nid) => s.edges_to(nid),
    }
}

fn render_edge_rows(rows: Vec<EdgeRow>, fmt: OutputFormat) -> String {
    let text: Vec<String> = rows.iter().map(render_edge_text).collect();
    let json: Vec<String> = rows.iter().map(render_edge_json).collect();
    format_lines(fmt, &text, &json)
}

fn render_claim_rows(rows: Vec<ClaimRow>, fmt: OutputFormat) -> String {
    let text: Vec<String> = rows.iter().map(render_claim_text).collect();
    let json: Vec<String> = rows.iter().map(render_claim_json).collect();
    format_lines(fmt, &text, &json)
}

fn render_claim_get(s: &CoreState, nid: &str, now: i64, fmt: OutputFormat) -> String {
    match (s.lease_on(nid, now), fmt) {
        (Some(r), OutputFormat::Text) => render_claim_text(&r),
        (None, OutputFormat::Text) => String::new(),
        (Some(r), OutputFormat::Json) => render_claim_json(&r),
        (None, OutputFormat::Json) => "null".to_string(),
    }
}

fn render_claim_history(s: &CoreState, nid: &str, fmt: OutputFormat) -> String {
    let rows = s.claim_history(nid);
    let text: Vec<String> = rows
        .iter()
        .map(|(t, r)| format!("{t} {}", render_claim_text(r)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|(t, r)| format!("{{\"recorded_at\":{},\"row\":{}}}", t, render_claim_json(r)))
        .collect();
    format_lines(fmt, &text, &json)
}

fn render_event_list(s: &CoreState, after: u64, limit: u64, fmt: OutputFormat) -> String {
    let rows = s.events_after(after, limit);
    let text: Vec<String> = rows
        .iter()
        .map(|(t, c)| format!("{t} {}", render_change_text(c)))
        .collect();
    let json: Vec<String> = rows
        .iter()
        .map(|(t, c)| {
            format!(
                "{{\"recorded_at\":{},\"change\":{}}}",
                t,
                render_change_json(c)
            )
        })
        .collect();
    format_lines(fmt, &text, &json)
}

fn ok_out(stdout: String) -> CliOutput {
    CliOutput {
        exit_code: ExitCode::Ok,
        stdout: Some(terminate(stdout)),
        stderr: None,
    }
}

fn err_out(fmt: OutputFormat, code: ExitCode, stderr: String) -> CliOutput {
    CliOutput {
        exit_code: code,
        stdout: None,
        stderr: Some(terminate(render_error(fmt, code, &stderr))),
    }
}

fn exit_of_store_error(e: &CoreError) -> ExitCode {
    match e {
        CoreError::NotFound(_) => ExitCode::NotFound,
        CoreError::Conflict(_) => ExitCode::Conflict,
        CoreError::Invariant(_) => ExitCode::InvariantViolation,
    }
}

fn store_error_message(e: &CoreError) -> String {
    match e {
        CoreError::Invariant(m) | CoreError::Conflict(m) | CoreError::NotFound(m) => m.clone(),
    }
}

impl CliState {
    fn empty() -> Self {
        Self { stores: Vec::new() }
    }

    fn lookup(&self, path: &str) -> StoreSlot {
        self.stores
            .iter()
            .find(|(p, _)| p == path)
            .map(|(_, slot)| slot.clone())
            .unwrap_or(StoreSlot::Missing)
    }

    fn put(&self, path: String, slot: StoreSlot) -> Self {
        let mut stores = vec![(path.clone(), slot)];
        stores.extend(self.stores.iter().filter(|(p, _)| p != &path).cloned());
        Self { stores }
    }
}

fn apply_setup(st: CliState, setup: &StoreSetup) -> CliState {
    match setup {
        StoreSetup::Missing(path) => st.put(path.clone(), StoreSlot::Missing),
        StoreSetup::Corrupt(path, msg) => st.put(path.clone(), StoreSlot::Corrupt(msg.clone())),
        StoreSetup::Init(path, now) => {
            st.put(path.clone(), StoreSlot::Valid(CoreState::init(*now)))
        }
    }
}

fn exec_write(
    st: &CliState,
    path: &str,
    s: &CoreState,
    now: i64,
    fresh: &str,
    cmd: &CliCmd,
) -> (CliState, CliOutput) {
    match cmd {
        CliCmd::ClaimAcquire(_, _, exp, _, _) | CliCmd::ClaimTransfer(_, _, exp, _, _) => {
            exec_claim_write(st, path, s, now, fresh, cmd, exp)
        }
        _ => exec_plain_write(st, path, s, now, fresh, cmd),
    }
}

fn exec_claim_write(
    st: &CliState,
    path: &str,
    s: &CoreState,
    now: i64,
    fresh: &str,
    cmd: &CliCmd,
    exp: &ExpirySpec,
) -> (CliState, CliOutput) {
    match resolve_expiry(now, exp) {
        None => (
            st.clone(),
            err_out(
                cmd.utility().format,
                ExitCode::UsageError,
                USAGE_OVERFLOW.to_string(),
            ),
        ),
        Some(expires_at) => apply_write_op(st, path, s, now, fresh, cmd, expires_at),
    }
}

fn exec_plain_write(
    st: &CliState,
    path: &str,
    s: &CoreState,
    now: i64,
    fresh: &str,
    cmd: &CliCmd,
) -> (CliState, CliOutput) {
    apply_write_op(st, path, s, now, fresh, cmd, 0)
}

fn apply_write_op(
    st: &CliState,
    path: &str,
    s: &CoreState,
    now: i64,
    fresh: &str,
    cmd: &CliCmd,
    expires_at: i64,
) -> (CliState, CliOutput) {
    match cmd.write_op(fresh, expires_at) {
        None => (
            st.clone(),
            err_out(
                cmd.utility().format,
                ExitCode::UsageError,
                USAGE_INVALID_WRITE.to_string(),
            ),
        ),
        Some(op) => finish_write(st, path, s, now, cmd.utility().format, op),
    }
}

fn finish_write(
    st: &CliState,
    path: &str,
    s: &CoreState,
    now: i64,
    fmt: OutputFormat,
    op: WriteOp,
) -> (CliState, CliOutput) {
    match step(s, now, op.clone()) {
        Ok((eid, s2)) => (
            st.put(path.to_string(), StoreSlot::Valid(s2)),
            ok_out(render_finished_write(fmt, eid, &op)),
        ),
        Err(e) => (
            st.clone(),
            err_out(fmt, exit_of_store_error(&e), store_error_message(&e)),
        ),
    }
}

fn render_finished_write(fmt: OutputFormat, eid: u64, op: &WriteOp) -> String {
    match op {
        WriteOp::AcquireClaim(_, _, _, claim_id) | WriteOp::TransferClaim(_, _, _, claim_id) => {
            render_claim_write_ok(fmt, eid, claim_id)
        }
        _ => render_write_ok(fmt, eid),
    }
}

fn open_store(
    st: &CliState,
    path: &str,
    cmd: &CliCmd,
    _now: i64,
) -> Result<(CliState, StoreSlot), (ExitCode, String)> {
    match (cmd, st.lookup(path)) {
        (CliCmd::StoreInit(_), StoreSlot::Missing) => {
            let s = CoreState::init(0);
            let st2 = st.put(path.to_string(), StoreSlot::Valid(s.clone()));
            Ok((st2, StoreSlot::Valid(s)))
        }
        (CliCmd::StoreInit(_), StoreSlot::Valid(s)) => Ok((st.clone(), StoreSlot::Valid(s))),
        (CliCmd::StoreInit(_), StoreSlot::Corrupt(msg)) => Err((ExitCode::StorageError, msg)),
        (_, StoreSlot::Missing) => Err((ExitCode::NotFound, MISSING_DB.to_string())),
        (_, StoreSlot::Corrupt(msg)) => Err((ExitCode::StorageError, msg)),
        (_, StoreSlot::Valid(s)) => Ok((st.clone(), StoreSlot::Valid(s))),
    }
}

fn exec_cmd(
    st: &CliState,
    env: &CliEnv,
    cmd: &CliCmd,
    path: &str,
    now: i64,
    slot: StoreSlot,
) -> (CliState, CliOutput) {
    match (cmd, slot) {
        (CliCmd::StoreInit(u), StoreSlot::Valid(_)) => {
            (st.clone(), ok_out(render_init_ok(u.format, path)))
        }
        (_, StoreSlot::Valid(s)) => exec_valid(st, env, cmd, path, now, &s),
        (_, StoreSlot::Missing) => (
            st.clone(),
            err_out(
                cmd.utility().format,
                ExitCode::NotFound,
                MISSING_DB.to_string(),
            ),
        ),
        (_, StoreSlot::Corrupt(msg)) => (
            st.clone(),
            err_out(cmd.utility().format, ExitCode::StorageError, msg),
        ),
    }
}

fn exec_valid(
    st: &CliState,
    env: &CliEnv,
    cmd: &CliCmd,
    path: &str,
    now: i64,
    s: &CoreState,
) -> (CliState, CliOutput) {
    if cmd.is_read() {
        (st.clone(), ok_out(exec_read(s, now, cmd)))
    } else {
        exec_write(st, path, s, now, &env.fresh_uuid, cmd)
    }
}

fn run_command(st: &CliState, env: &CliEnv, cmd: &CliCmd) -> (CliState, CliOutput) {
    let path = resolve_target(env, cmd.utility());
    let now = resolve_now(env, cmd.utility());
    match open_store(st, &path, cmd, now) {
        Err((code, msg)) => (st.clone(), err_out(cmd.utility().format, code, msg)),
        Ok((st2, slot)) => exec_cmd(&st2, env, cmd, &path, now, slot),
    }
}

fn step_cli(st: &CliState, env: &CliEnv) -> (CliState, CliOutput) {
    match parse_args(&env.argv) {
        Err(reason) => (
            st.clone(),
            err_out(
                requested_format(&env.argv),
                ExitCode::UsageError,
                format!("USAGE: {}", usage_message(&reason)),
            ),
        ),
        Ok(Parsed::Help(topic)) => (st.clone(), ok_out(help_text(&topic))),
        Ok(Parsed::Version) => (st.clone(), ok_out(VERSION_TEXT.to_string())),
        Ok(Parsed::Command(cmd)) => run_command(st, env, &cmd),
    }
}

fn output_to_trace(out: CliOutput) -> CliTraceOutput {
    CliTraceOutput {
        exit_code: out.exit_code as u8,
        stdout: out.stdout.unwrap_or_default(),
        stderr: out.stderr.unwrap_or_default(),
    }
}

fn env_of(command: &CliCommand) -> CliEnv {
    CliEnv {
        argv: command.argv.clone(),
        env_db: command.env_db.clone(),
        sys_clock: command.clock,
        fresh_uuid: command.uuid.clone(),
    }
}

pub fn run_trace(setups: &[StoreSetup], commands: &[CliCommand]) -> Vec<CliTraceOutput> {
    let mut st = CliState::empty();
    for setup in setups {
        st = apply_setup(st, setup);
    }
    let mut outputs = Vec::new();
    for command in commands {
        let (next, out) = step_cli(&st, &env_of(command));
        st = next;
        outputs.push(output_to_trace(out));
    }
    outputs
}
