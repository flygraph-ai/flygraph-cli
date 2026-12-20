# flygraph-cli

Flygraph gives AI agents and developers a local, append-only graph that records every change as an event. The design is formally verified: a Lean 4 model and a Rust oracle check the behavior of the store. The `flygraph` program writes deterministic JSON to stdout, and it leases nodes to agents with claims. `flygraph ready` lists the work that is ready to start. The program is one binary with bundled SQLite, and it needs no external server.

`flygraph` is the command-line interface for `flygraph-core`.

## Install

### Homebrew

```sh
brew install flygraph-ai/tap/flygraph
```

### Install script

The script installs `flygraph` in `~/.local/bin`. It does not use `sudo`.

```sh
curl -fsSL https://raw.githubusercontent.com/flygraph-ai/flygraph-cli/main/install.sh | sh
```

Set `FLYGRAPH_INSTALL_DIR` to install `flygraph` in a different directory. Set `FLYGRAPH_VERSION` to install a specified version, for example `0.2.0`.

The script supports macOS and Linux. On Windows, use a prebuilt binary or Cargo.

### Cargo

```sh
cargo binstall flygraph-cli
```

```sh
cargo install flygraph-cli
```

### Prebuilt binaries

Download the archive for your platform from [GitHub Releases](https://github.com/flygraph-ai/flygraph-cli/releases). Check the archive against `SHA256SUMS.txt`. Each archive contains `flygraph`, `LICENSE`, and `README.md`.

### Agent skill and Claude Code plugin

```sh
npx skills add flygraph-ai/flygraph-cli
```

```sh
claude plugin marketplace add flygraph-ai/flygraph-cli
claude plugin install flygraph@flygraph
```

## Build from source

Build the program:

```sh
cargo build --release
```

Install the program:

```sh
cargo install --path .
```

The binary name is `flygraph`.

## Use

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

## Store files

Keep the store on a local disk. SQLite WAL mode uses shared memory. A network file system does not support shared memory reliably.

The store uses WAL mode. WAL mode creates `-wal` and `-shm` files beside the store file.

A store file that the program cannot write causes exit code `6`. A `--db` path that is a directory causes exit code `6`.

The library is [flygraph-core](https://github.com/flygraph-ai/flygraph-core).

License: MIT
