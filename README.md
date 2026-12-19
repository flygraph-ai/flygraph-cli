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

Run `flygraph --help` to print the command list.

Run `flygraph init` or `flygraph store init` to create a store.

The default database path is `.flygraph/flygraph.db`.

If you omit `--format`, the program writes JSON.

`--format text` and `--format json` are valid.

The library is [flygraph-core](https://github.com/flygraph-ai/flygraph-core).

License: MIT
