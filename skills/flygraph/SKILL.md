---
name: flygraph
description: Store and query a local, append-only event-sourced graph with the flygraph CLI. Use when an agent must track tasks or work items as nodes, record dependencies as edges, find ready unclaimed work, lease nodes with claims, or read the event history of a local SQLite store.
license: MIT
compatibility: Requires the flygraph binary (version 0.2.0 or later) on PATH and a writable local directory for the SQLite store. Works on macOS, Linux, and Windows.
---

# flygraph

`flygraph` is a command-line interface to a local, append-only event-sourced graph in SQLite. It needs no server. Every command is one process: it opens the store, does one operation, writes the result, and exits.

## Setup

1. Check that the binary exists: `flygraph --version` prints `flygraph <version>`.
2. Create the store once: `flygraph init`. This writes `.flygraph/flygraph.db` in the current directory.
3. Select another store with `--db <path>` or the `FLYGRAPH_DB` environment variable. `--db` wins over `FLYGRAPH_DB`, and `FLYGRAPH_DB` wins over the default path.
4. Keep the store on a local disk, not on a network file system.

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
