# Build order and Plan-mode procedure

The developer's required workflow. In Plan mode, produce a plan in this structure; in Scaffold/Add mode, follow the phases and respect the gates.

## Plan mode: intake questions (ask only what is not already answered)

1. What does the tool do, in one sentence, and who runs it (CI, Airflow task, a teammate at a terminal)?
2. Does it need **concurrent I/O**? (Default: no, sync. Yes only for many parallel API calls or a long-lived service.)
3. Which databases and external systems are touched (SingleStore, Snowflake, Databricks, Vault, Airflow, Jira, Google Chat, GitLab)?
4. What is the **work item**, and what identifies "the same item" when diffing desired vs current state? (Open question in decisions.md.)
5. Which inputs does it take (files, zips, config, flags) and what does a **valid** set look like? (Needed for phases 5 and 6.)
6. What state does it write (tables, files, tickets) and what does a safe re-run look like?
7. What should the end user see on success and on partial failure?

## Plan output format

1. **Crates**: name, one-line responsibility, dependencies (edges), Cargo features.
2. **Public surface per crate**: type and function signatures (names + parameters only, SQL-readable).
3. **Spec per public function**: inputs, output, errors, one example in/out. Keep it a few lines.
4. **Test list per crate**: test names written as sentences (`except_removes_items_already_deployed`).
5. **Phase gates** (below) with the exact commands for each gate.
6. **Valid-input set** for happy-flow validation (1–3 scenarios).
7. **Break-it matrix** tailored to the tool (below).
8. **Open questions** and assumptions.

## Phases and gates

### Phase 1: Create the crates
- Workspace `Cargo.toml` with shared lints, `rust-toolchain.toml`, `rustfmt.toml`, CI file, devcontainer.
- Every crate exists with an empty `lib.rs` (a one-sentence `//!`), correct dependency edges.
- **Gate:** `cargo check --workspace` passes.

### Phase 2: Types and functions with dummy logic
- Public types and function signatures exist. Bodies return placeholders: `Ok(true)`, `Ok(())`, empty `Vec`, `Default::default()`.
- Dummy logic must be *obviously* dummy (a `// dummy` marker is the one allowed comment) so nothing is mistaken for real behaviour.
- The bin parses its arguments and calls the chain end to end, printing the dummy results. `--help` already exists at every level.
- **Gate:** `cargo check --workspace` and `cargo clippy --workspace -- -D warnings` pass; the bin runs without panicking.

### Phase 3: Per crate, in dependency order (leaves first)
For one crate at a time:
1. Write tests for every public function to the spec (hand-written fakes for ports). Run them: they should **fail** against dummy logic (red).
2. Implement the crate's logic until its tests pass (green).
3. Add one test per public function at minimum (kit crates), plus the spec's error cases.
- **Gate per crate:** `cargo test -p <crate>` and `cargo clippy -p <crate> -- -D warnings` pass. Do not start the next crate before this passes.

### Phase 4: Iterate until the framework is complete
- Wire crates together, fill the domain crate and the thin bin, add integration tests that use fakes for DB/HTTP.
- Re-run the whole workspace tests after each crate lands.
- **Gate:** `cargo test --workspace` and clippy pass; every flag appears in `--help` (contract test).

### Phase 5: Happy-flow validation
- Run the real tool **1–3 times** with a selection of valid inputs from the plan (e.g., first deploy, an incremental re-run, a preview run).
- Check: expected output, preview `.sql` file content, audit file, JSON log, exit code 0.
- **Gate:** all scenarios behave as specified. Record results in `happy-flow-report.md`.

### Phase 6: Break-it dry runs
Only after phase 5 passes. Try to break the tool in several ways; record each attempt in `breakit-report.md` with the command, what happened, and a verdict.

| Area | Try |
|---|---|
| Input | empty input, one item, huge input, duplicates, malformed files, wrong extension, unicode/space paths, missing files |
| Config | missing required key, alias spellings (`pwd`/`pass`), conflicting layers, bad TOML/JSON, unknown keys, wrong types |
| Secrets | missing secret, wrong role, Vault unreachable, secret printed anywhere? (grep logs) |
| Database | connection refused, bad credentials, statement failing mid-batch under each `OnError`, timeout, read-only user |
| Filesystem | unwritable preview/log path, missing directories, existing files, disk-full simulation if feasible |
| CLI | unknown flag, conflicting flags, `--help` at every level, `help <topic>`, non-TTY, `NO_COLOR`, very narrow terminal |
| Lifecycle | Ctrl-C mid-run, re-run after partial failure, `--retry-failed` with a hand-edited audit file, idempotent re-run |
| Concurrency | two runs at once (documented behaviour or a lock), if relevant |

**Pass criteria:** no panic or backtrace shown to the user; the error names the key/path/endpoint; exit code matches the documented table; audit file and JSON log written; no half-applied state that goes unreported. Anything that fails becomes a test in the owning crate (back to phase 3 for that crate).

## Test conventions
- Tests live beside the code (`#[cfg(test)]`); integration tests in `tests/`.
- Test names are sentences: `standardize_url_adds_https_when_scheme_missing`.
- Ports have hand-written fakes in a `testing` module; one shared **contract test** per port that every adapter must pass.
- Golden/fixture files (SQL inputs, TOML rules) live in `tests/fixtures/`; compare outputs to expected files.
- Every public function in a kit crate has at least one test.
