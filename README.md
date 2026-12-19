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

The default database path is `.flygraph/flygraph.db`.

If you omit `--format`, the program writes JSON.

`--format text` and `--format json` are valid.

`claim acquire` and `claim transfer` write `event_id` and `claim_id`.

On error, JSON mode writes a JSON object on stderr. `--format text` writes `KIND: message`.

A non-empty stdout or stderr ends with a newline.

The library is [flygraph-core](https://github.com/flygraph-ai/flygraph-core).

License: MIT
