---
name: flygraph
description: Store and query a local, append-only event-sourced graph with the flygraph CLI. Use when an agent must model entities as nodes and relationships as edges, for example tasks, services, concepts, or dependencies, find ready unclaimed work, lease nodes with claims, or read the event history of a local SQLite store.
license: MIT
compatibility: Requires the flygraph binary (version 0.2.0 or later) on PATH and a writable local directory for the SQLite store. Works on macOS, Linux, and Windows.
---

# flygraph

`flygraph` is a command-line interface to a local, append-only event-sourced graph in SQLite. It needs no server. Every command is one process: it opens the store, does one operation, writes the result, and exits.

## Install / Bootstrap

If `flygraph` is not on PATH, install it without `sudo`:

```sh
curl -fsSL https://raw.githubusercontent.com/flygraph-ai/flygraph-cli/main/install.sh | sh
```

The script installs `flygraph` in `~/.local/bin`. Set `FLYGRAPH_INSTALL_DIR` to install it in a different directory, for example `FLYGRAPH_INSTALL_DIR="$HOME/bin"`. If the install directory is not on PATH, add it:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Then run `flygraph --version`. It prints `flygraph <version>`. The script supports macOS and Linux.

## Setup

1. Check that the binary exists: `flygraph --version` prints `flygraph <version>`.
2. Create the store once: `flygraph init`. This writes `.flygraph/flygraph.db` in the current directory.
3. Select another store with `--db <path>` or the `FLYGRAPH_DB` environment variable. `--db` wins over `FLYGRAPH_DB`, and `FLYGRAPH_DB` wins over the default path.
4. Keep the store on a local disk, not on a network file system.
5. Do not check `.flygraph/` into version control; for example, add `.flygraph/` to `.gitignore`. The directory holds the local SQLite store and its WAL sidecar files. If you select another store with `--db <path>` or `FLYGRAPH_DB`, do not check that store file into version control.

Run `flygraph --help` for the command list. Run `flygraph <space> <action> --help` for the flags of one command.

## Output contract

- The default output is JSON. Use `--format text` only when a human reads the output.
- Success writes to stdout and exits `0`. An error writes nothing to stdout, writes the error to stderr, and exits with a non-zero code.
- A JSON error on stderr is one object: `{"code":"<KIND>","exit_code":<n>,"message":"<text>"}`.
- A non-empty stdout or stderr ends with a newline.
- Always check the exit code before you parse stdout.

| Exit code | Kind | Meaning |
|---|---|---|
| 0 | ok | The command succeeded |
| 2 | USAGE | Invalid arguments, flags, or values |
| 3 | NOT_FOUND | The store does not exist, or a write targets an unknown node, edge, or claim |
| 4 | CONFLICT | Claim conflict, for example the node already holds an active lease |
| 5 | INVARIANT | The operation breaks a store invariant |
| 6 | STORAGE | Storage failure, for example an empty, corrupt, read-only, or directory path |

Reads of a missing node, edge, or claim exit `0`. List reads such as `node get` write `[]`. `edge get` and `claim get` write `null`. Exit `3` occurs when the store does not exist, or when a write such as `node retire`, `claim retire`, or `claim transfer` targets an unknown node or claim. On exit `3` with `database does not exist`, run `flygraph init` first. Do not retry a command that exits `2`. On exit `4`, another holder has the lease: pick other work or try later.

## Commands

| Command | Purpose |
|---|---|
| `flygraph init` / `flygraph store init` | Create a store |
| `flygraph store clock` | Print `last_recorded_at` |
| `flygraph vocab add <kind>` / `vocab retire <kind>` / `vocab list` | Manage node and edge kinds |
| `flygraph node record <node_id> <kind> [--value <string>]` | Add a kind (with an optional value) to a node |
| `flygraph node retire <node_id>` | Retire a node |
| `flygraph node get <node_id> [--view rows\|nodes]` | Read the active kinds of a node |
| `flygraph node list [--all-of <kind>] [--none-of <kind>] [--limit <nat>] [--view rows\|nodes]` | List active nodes |
| `flygraph node unclaimed [...]` | List active nodes with no active lease |
| `flygraph ready` / `flygraph node ready` | List unclaimed nodes that are not blocked |
| `flygraph node history <node_id>` | Read the history of a node |
| `flygraph edge record <edge_id> <src_node_id> <dst_node_id> <kind>` | Add an edge |
| `flygraph edge retire <edge_id> <src_node_id> <dst_node_id>` | Retire an edge |
| `flygraph edge get <edge_id>` / `edge list [--from <node_id>] [--to <node_id>]` | Read edges |
| `flygraph claim acquire <node_id> <holder> (--ttl <i64> \| --expires-at <i64>) [--claim-id <uuid>]` | Lease a node |
| `flygraph claim transfer <claim_id> <holder> (--ttl <i64> \| --expires-at <i64>) [--claim-id <uuid>]` | Renew or hand over a lease |
| `flygraph claim retire <claim_id>` | Release a lease |
| `flygraph claim list` / `claim get <node_id>` / `claim history <node_id>` | Read leases |
| `flygraph event list [--after <nat>] [--limit <nat>]` | Read the event log |

Global flags: `--db <path>`, `--now <i64>`, `--format text|json`. Write a flag as `--flag value` or `--flag=value`.

## Vocabulary

The vocabulary is the set of kinds that a node or an edge can use. A kind is a label that you choose. Nodes and edges share one vocabulary. Flygraph does not define node types, relation types, or property keys of its own, so the vocabulary is your schema.

- Add a kind before a node or an edge uses it: `flygraph vocab add <kind>`. A write with a kind that is not in the active vocabulary exits `5` with `kind unknown or retired`.
- List the active kinds: `flygraph vocab list` prints `{"version":<n>,"kinds":[...]}`.
- Retire a kind that you no longer use: `flygraph vocab retire <kind>`. Rows that already carry the kind stay readable and still match `--all-of` and `--none-of`, but a new write of that kind exits `5`. You cannot add a retired kind again.

A new store holds only the two seed kinds, `flygraph:retired` and `flygraph:lease`. The prefix `flygraph:` is reserved: `vocab add` rejects a name with this prefix, and you cannot retire a seed kind.

- `flygraph:retired` marks a retired node or edge. `node retire` and `edge retire` record it.
- `flygraph:lease` is for claims. A node or an edge cannot use it as a label.

A node can carry more than one kind. Each kind on a node holds one optional text value, set with `node record <node_id> <kind> --value <string>`, and the latest write for a kind wins. Use a kind with a value as a named attribute, for example `owner` with the value `team-payments`. An edge has one kind, which names the relation.

Choose a small, consistent vocabulary and write it down before you build the graph. Use the same spelling every time, because `--all-of`, `--none-of`, `--depends-on`, and `--done-kind` match the kind exactly. A prefix such as `kb:` is a convention that groups the kinds of one domain. The store accepts any other string as a kind, so prefer short, lowercase names without spaces. The bare word `retired` is an ordinary kind and does not retire anything.

## Planning and Building a Graph

Flygraph is a general-purpose graph, not only a work graph. Use it for a knowledge graph, a map of services and systems, a dependency graph, a research or entity graph, or a release or workflow graph. Claims and `ready` are optional tools for coordination between agents.

1. Define the vocabulary first. List the node kinds, the edge kinds, and the kinds that carry a value. Decide if agents must coordinate with `ready` or claims. Add each kind with `flygraph vocab add <kind>`. Dry-run a non-trivial vocabulary in a throwaway store, for example with `--db /tmp/flygraph-dryrun.db`, and record the exact spellings in a project `SCHEMA.md`.
2. Choose stable, readable node IDs, for example `svc/api` or `concept/graph`. A node starts when you record its first kind with `node record <node_id> <kind>`. Record more kinds on the same node ID to add labels or attributes.
3. Model each relationship as a directed edge with `edge record <edge_id> <src_node_id> <dst_node_id> <kind>`. Both endpoints must exist. A kind cannot be removed from a node once recorded. Record a bare flag kind only when a state is final, for example `done`, `answered`, or `killed`. Keep mutable state in `--value`: record the same kind again with a new `--value`. Retire an obsolete node with `node retire <node_id>` or an obsolete edge with `edge retire <edge_id> <src_node_id> <dst_node_id>`. Retirement is permanent. To correct wrong data or flags on a node, retire its incident edges first, then retire the node, then record a corrected node under a new ID. If you retire the node first, `edge retire` on an incident edge exits `5` with `edge endpoint node is retired`. Earlier writes stay in the append-only history: read `node history <node_id>` for one node and `event list` for the full log.
4. Query the graph with `node list --all-of <kind>`, `node get <node_id>`, `edge list --from <node_id>`, and `edge list --to <node_id>`. Use `--view nodes` to get one JSON object per node with a `kinds` array. `node list` and `ready` filter by kind only, not by `--value`. Pipe the JSON stdout to `jq` to filter on values.

Example: a small map of services. `svc/web` calls `svc/api`, and `svc/api` reads `db/orders`.

```sh
flygraph init
flygraph vocab add service
flygraph vocab add database
flygraph vocab add owner
flygraph vocab add calls
flygraph vocab add reads
flygraph node record svc/web service
flygraph node record svc/api service
flygraph node record db/orders database
flygraph node record svc/api owner --value team-payments
flygraph edge record e/web-api svc/web svc/api calls
flygraph edge record e/api-db svc/api db/orders reads
flygraph node list --all-of service --view nodes
```

```json
[{"node_id":"svc/api","kinds":[{"event_id":10,"kind":"owner","value":"team-payments"},{"event_id":8,"kind":"service","value":null}]},{"node_id":"svc/web","kinds":[{"event_id":7,"kind":"service","value":null}]}]
```

```sh
flygraph edge list --from svc/api
```

```json
[{"event_id":12,"edge_id":"e/api-db","src_node_id":"svc/api","dst_node_id":"db/orders","kind":"reads"}]
```

To change the owner, record `owner` again with a new value. `node history svc/api` then shows both values. To remove the call from `svc/web` to `svc/api`, run `flygraph edge retire e/web-api svc/web svc/api`. After that, `edge list` no longer shows `e/web-api`, and `event list` still shows both edge events.

## Find ready work

`ready` returns unclaimed nodes that are not blocked. A node is blocked when it has an active `--depends-on` edge to a node that has no `--done-kind`. If you omit `--depends-on`, `ready` returns the same nodes as `node unclaimed`. `--depends-on` and `--done-kind` can repeat. `--limit` applies after the ready filter and counts distinct nodes.

Use `--view nodes` to get one JSON object per node, with a `kinds` array:

```sh
flygraph ready --depends-on depends --done-kind pass --view nodes
```

```json
[{"node_id":"step-1","kinds":[{"event_id":5,"kind":"check","value":null}]}]
```

## Lease, renew, and release work

There is no `claim renew` command. Renew a lease with `claim transfer`, which replaces a live lease with a new lease and returns a new `claim_id`.

1. Acquire: `flygraph claim acquire <node_id> <holder> --ttl <seconds>`. The output is `{"event_id":<n>,"claim_id":"<uuid>"}`. Keep the `claim_id`.
2. Renew or hand over: `flygraph claim transfer <claim_id> <holder> --ttl <seconds>`. The output has the new `claim_id`. Keep it for the next call.
3. Finish: record the done kind with `flygraph node record <node_id> <done-kind>`, then release with `flygraph claim retire <claim_id>`.

Give exactly one of `--ttl <i64>` or `--expires-at <i64>`. Times are Unix seconds. If you omit `--claim-id`, the program generates a random UUID.

## Example workflow

```sh
flygraph init
flygraph vocab add check
flygraph vocab add pass
flygraph vocab add depends
flygraph node record step-1 check
flygraph node record step-2 check
flygraph edge record e1 step-2 step-1 depends
flygraph ready --depends-on depends --done-kind pass --view nodes
flygraph claim acquire step-1 agent-a --ttl 600
flygraph node record step-1 pass
flygraph claim retire <claim_id from acquire>
flygraph ready --depends-on depends --done-kind pass --view nodes
```

In this workflow, `step-2` depends on `step-1`. After `step-1` gets the kind `pass` and its lease ends, `ready` returns `step-1` and `step-2`.
