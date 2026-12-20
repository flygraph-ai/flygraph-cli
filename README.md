# flygraph-cli

`flygraph` is the command-line interface for `flygraph-core`.

Build the program:

```sh
cargo build --release
```

Install the program:

```sh
cargo install --path .
```

The binary name is `flygraph`.

Run `flygraph --help`, `flygraph -h`, or `flygraph help` to print the command list, global flags, and exit codes.

Run `flygraph --version` or `flygraph -V` to print the program version.

Run `flygraph <space> --help` or `flygraph <space> <action> --help` to print the contract for that command.

Run `flygraph help <space>` or `flygraph help <space> <action>` to print the same contract.

Write a flag as `--flag value` or `--flag=value`.

Put `--db`, `--now`, and `--format` before the command or after the command arguments.

Run `flygraph init` or `flygraph store init` to create a store.

Run `flygraph ready` or `flygraph node ready` to list unclaimed nodes that are not blocked.

A node is blocked when it has an active `--depends-on` edge to a node that has no `--done-kind`.

`--depends-on` and `--done-kind` can repeat. Multiple values combine with OR.

If you omit `--depends-on`, `ready` returns the same nodes as `node unclaimed`.

`--limit` applies after the ready filter. The limit counts distinct nodes.

`ready` reads unclaimed nodes, active edges, and active nodes. Concurrent writers can change the store between those reads.

`--view rows` is the default for `node get`, `node list`, `node unclaimed`, and `node ready`.

`--view nodes` with JSON writes one object per node. The `kinds` array keeps row order.

`--format text` writes one row per line for every `--view` value.

The default database path is `.flygraph/flygraph.db`.

If you omit `--format`, the program writes JSON.

`--format text` and `--format json` are valid.

`claim acquire` and `claim transfer` write `event_id` and `claim_id`.

On error, JSON mode writes a JSON object on stderr. `--format text` writes `KIND: message`.

A non-empty stdout or stderr ends with a newline.

The library is [flygraph-core](https://github.com/flygraph-ai/flygraph-core).

License: MIT
