# flygraph-cli

`flygraph-cli` is the command-line interface for `flygraph-core`.

Build the program:

```sh
cargo build --release
```

Install the program:

```sh
cargo install --path .
```

The binary name is `flygraph-cli`.

Run `flygraph-cli --help` to print the command list.

Run `flygraph-cli init` or `flygraph-cli store init` to create a store.

The default database path is `.flygraph/flygraph.db`.

The library is [flygraph-core](https://github.com/flygraph-ai/flygraph-core).

License: MIT
