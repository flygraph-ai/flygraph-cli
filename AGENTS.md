# AGENTS.md: flygraph-cli (Command-Line Interface for flygraph-core)

## 1. Mission and Scope
This repository is the **command-line interface** for the `flygraph-core` Rust library (https://github.com/flygraph-ai/flygraph-core). It is a binary crate (Edition 2024, MSRV 1.89). `flygraph-core` stays library and storage only; this repository holds the CLI.

This file holds rules only. It does not describe the code: read `src/` for what the CLI does, and `tests/flygraph-cli.lean` for the commands, flags, exit codes, output formats, and why they hold.

These rules inherit the rules of `flygraph-core/AGENTS.md`, adapted to the CLI.

---

## 2. Repository Layout and Strict Build Order
Keep the layout flat (max 2 directory levels; **no** `utils.rs`, `helpers.rs`, or `common.rs` in `src/`). Build and verify strictly in order. Do not start Step N+1 until Step N passes Section 5:

| Step | Path | Responsibility |
|---|---|---|
| **0** | `tests/flygraph-core.lean`, `tests/flygraph-cli.lean`, `tests/flygraph-cli-trace.lean`, then `tests/oracle/mod.rs` | Always proofs first. Before any other work, suggest to the owner the definitions and lemmas the change needs; once the files are unlocked, state and prove them in the model, bring the oracle up to the model, and compare the two |
| **1** | `src/main.rs`, `src/args.rs`, `src/exec.rs`, `src/format.rs` | The CLI binary over the public `flygraph_core` API. `GraphStore` is the only write boundary |
| **2** | `tests/` | Differential tests against the Lean trace, separate CLI `proptest!`s, and real-filesystem tests |

| Path | EDIT | NOTE |
|---|---|---|
| `README.md` | EDITABLE | Ultra-minimal user documentation in ASD-STE100 (Simplified Technical English) |
| `tests/flygraph-core.lean` | READ ONLY | The Lean core model, copied from `flygraph-core`. Change it only when the owner unlocks it for the task (Step 0) |
| `tests/flygraph-cli.lean` | READ ONLY | The Lean CLI model: parser, command execution, exit codes, and output formats. Change it only when the owner unlocks it for the task (Step 0) |
| `tests/flygraph-cli-trace.lean` | READ ONLY | Prints CLI traces for comparison with the oracle and the binary. Change it only when the owner unlocks it for the task, and change its output format and the readers in `tests/common/mod.rs` together |
| `tests/oracle/mod.rs` | READ ONLY | Rust transcription of the Lean models. Do not call it from `src/`; change it only when the owner unlocks it for the task, and only to follow the model |

---

## 3. Rules the Model and the Tests Do Not Hold
Nothing fails when one of these is broken, so this section is the only guard:

- **Library boundary.** `src/` uses only the public `flygraph_core` API (`GraphStore`, `StoreError`, `Change`, row types, `Uuid`). Do not open SQLite directly, and do not depend on `rusqlite`.
- **Strict isolation.** `src/` must never `mod`, `include!`, `include_str!`, or otherwise pull in `tests/oracle/mod.rs` or any test code. The binary is verified independently against the Lean model and the oracle through separate CLI `proptest!`s in `tests/`.
- **Dependencies.** `[dependencies]` contains only `flygraph-core = "1.0.0"`. `src/` uses only the Rust standard library and `flygraph_core`. Add a runtime crate only when the owner approves it, for example for a future export format. `proptest` stays a dev-dependency.
- **Documentation.** Keep `README.md` ultra-minimal in ASD-STE100. Do not add narrative documentation (`docs/guide.md` is out of scope). State only behavior that the tests verify, so the docs never drift from the code.

---

## 4. Explicit Anti-Patterns (DO NOT DO)
- **DO NOT** use a CLI framework, argument parser crate, or serialization crate (`clap`, `serde`, `serde_json`, `anyhow`).
- **DO NOT** write comments of any kind in any file in the repo: no Rust `//`, `///`, or `//!`, no Lean `--` or `/- -/`, no SQL `--` or `/* */`, no `#` in TOML, shell, or `.gitignore`. Reasoning belongs in commit messages. The only exceptions are the header Cargo generates in `Cargo.lock` and the `#!` line of a shell script.
- **DO NOT** use `.unwrap()` or `.expect()` anywhere in `src/`.
- **DO NOT** change `tests/differential.rs`, `tests/common/mod.rs`, or `tests/axioms.rs` to weaken a comparison with the Lean model.
- **DO NOT** add a CLI, binary, or command to `flygraph-core`.

---

## 5. Verification and Definition of Done
No step or PR is complete until every check below passes with zero errors or warnings:

```bash
python3 .github/zero_comments.py
cargo check --locked
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings -W clippy::unwrap_used -W clippy::expect_used -W clippy::cognitive_complexity
cargo +1.89 clippy --locked --all-targets -- -D warnings -W clippy::cognitive_complexity
cargo +1.89 clippy --locked -- -D warnings -W clippy::unwrap_used -W clippy::expect_used -W clippy::cognitive_complexity
cargo test --locked
cargo +1.89 test --locked
cat tests/flygraph-core.lean tests/flygraph-cli.lean tests/flygraph-cli-trace.lean | lean --stdin
cargo deny check advisories bans licenses sources
```

| Check | Requirement |
|---|---|
| **Dependencies (`Cargo.toml`)** | `[dependencies]` contains only `flygraph-core = "1.0.0"` from crates.io |
| **Formatting (`cargo fmt`)** | 100% formatted with zero diff |
| **Lint and complexity (`clippy`)** | Zero warnings; `.unwrap()` and `.expect()` banned in `src/`; `cognitive-complexity-threshold = 10` in `clippy.toml` |
| **MSRV** | Builds and passes tests on Rust 1.89, stable, and macOS stable |
| **Differential suite** | The oracle matches the Lean trace; the binary matches the Lean trace through `cli_matches_lean_trace`; separate CLI `proptest!`s cover the parser, the environment boundary, and real filesystem paths |
| **Formal proof (`lean`)** | The concatenated Lean files exit 0 with no output, on the version `lean-toolchain` pins (leanprover/lean4:v4.37.1); no `sorry` |
| **Zero comments** | `python3 .github/zero_comments.py` exits 0 |
| **Supply chain** | `cargo deny check advisories bans licenses sources` passes |
