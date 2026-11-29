---
name: rust-building-blocks
description: The developer's personal Rust framework and style guide for data/automation tooling (CLI deploy tools, Airflow/dbt helper binaries, reusable library crates). Use for ANY Rust work in a project with a Cargo.toml or .rs files: planning a new Rust project or framework, scaffolding a workspace or kit-* crate, adding a manager/client/handler/port, reviewing Rust code against house style, or explaining Rust concepts through Python analogies. Covers the SQL-like fluent code style, the plan-then-crates-then-dummy-logic-then-tests build order, ADBC database access, preview-to-.sql dry runs, layered config, multi-level --help, structured outcomes, and dual-sink logging.
---

# Rust Building Blocks (house style)

This skill encodes how this developer wants Rust written. The developer is **new to Rust** (tutorial level), comes from a Python framework built on reusable "building block" modules, and ships **prebuilt release binaries to a team that does not know Rust**. Everything here is tuned for that: code must be easy to read, easy to run, and hard to misuse from the command line.

Read the reference files on demand; do not load them all up front.

## Hard rules (always apply)

1. **Code reads almost like SQL.** Flow must be clear from the names and the parameters that are called and modified. Fluent, one-clause-per-line pipelines; no cleverness. See [references/style-guide.md](references/style-guide.md) and [examples/sql_style.rs](examples/sql_style.rs).
2. **Sync by default.** Use `tokio` only when the project genuinely needs concurrent I/O (many parallel API calls, a long-lived service). When it is not obvious, ask once in Plan mode. Never add async "just in case".
3. **All database access goes through ADBC** (SingleStore, Databricks, Snowflake, Postgres, anything else). One `Warehouse`/`DatabaseClient` port, one ADBC-backed adapter; vendors differ only by driver name and options. No per-vendor client libraries and no ODBC. For how the SingleStore driver is loaded, follow the existing Rust dbt v2 adapter's code instead of guessing API names.
4. **Preview mode never touches the database with writes.** It writes every would-be-executed statement to a `.sql` file (plain statements ending in `;`, DBeaver-importable). Reads needed to compute the plan are allowed. Implemented as an adapter swap at the composition root. See [references/cli-and-config.md](references/cli-and-config.md).
5. **Every tool has a multi-level `--help`** that can guide an end user through all options, env vars, config keys, exit codes, and examples. A test must fail if a flag is missing from help.
6. **Prefer lightweight.** Do not add a crate or abstraction that more than a small amount of code could replace. `--explain-config`, rule explanations, and similar nice-to-haves only get built if they stay small.
7. **Fail fast on setup, isolate on batch.** Config/auth/wiring errors abort with a clear message that names the key, path, or endpoint. Per-item failures follow the `OnError` policy and end up in a structured report and JSON audit file.
8. **Logging only observes.** The `log()` facade never raises and never changes control flow.
9. **Push back once, then comply.** If a preference or the user's request makes the code worse, say so in one or two sentences with the reason, then do what they decided.
10. **Teach as you go.** Whenever a Rust concept appears that the developer has not seen in this conversation, add a short Python analogy (1–3 lines). See [references/python-to-rust.md](references/python-to-rust.md). Keep code comments minimal; put teaching in the reply, not in the code.

## Modes

Pick the mode from the request; say which mode you are in.

### Plan
For a new project or a big feature. Do not write code. Produce a plan that follows the **build order** below, using the intake questions in [references/build-order.md](references/build-order.md). Output: crate list with responsibilities, public function/type signatures per crate, spec per public function (inputs, outputs, errors), test list per crate, phase gates, and the break-it test matrix.

### Scaffold
Create the workspace and crates from [templates/](templates/), with dummy logic. Always stop at the end of phase 2 of the build order (everything compiles, nothing real is implemented) unless asked to continue. Start with `cargo check`.

### Add
Add a client, handler, rule type, subcommand, or kit crate to an existing codebase. First read the existing crates and match them. Follow the [new-crate checklist](checklists/new-crate.md): signature, dummy logic, test, implementation, help text.

### Review
Review Rust code against this skill. Use [checklists/review.md](checklists/review.md). Report deviations grouped as **must fix** (hard rules), **should fix** (style), **consider** (idiom). Quote the line and show the corrected version in house style.

(There is deliberately no Python-port mode: the Rust framework is a full overhaul with no interop.)

## The build order (summary)

Full detail in [references/build-order.md](references/build-order.md).

1. **Create the crates.** Empty workspace and crates, correct dependency edges, `cargo check` green.
2. **Types and functions with dummy logic.** Public signatures and types exist; bodies return placeholder values (`Ok(true)`, empty `Vec`, default structs). Everything compiles.
3. **Per crate, in dependency order (leaves first):** write tests for the public functions to the spec, watch them fail, implement the logic until they pass. Finish a crate before starting the next.
4. **Iterate** across crates until the framework is complete; then wire the thin bin.
5. **Happy-flow validation:** run the whole tool 1–3 times on a selection of valid inputs.
6. **Break-it dry runs:** try to break it in several ways (matrix in the build-order reference).

Do not skip ahead: no real logic before the crate exists and compiles with dummies; no next crate before the current crate's tests pass.

## Architecture in one screen

- **Many small crates** (`kit-log`, `kit-config`, `kit-secrets`, `kit-db`, `kit-outcome`, `kit-plan`, `kit-rules`, `kit-cli`, `kit-process`, `kit-integrations`, `kit-app`), shared across projects as **Git dependencies**. Vendor adapters are **Cargo features**.
- **Composition root**: an explicit builder produces an `AppContext`; handlers receive `&AppContext`. Boundaries are `Arc<dyn Trait>`; the context also exposes concrete types when vendor-specific calls are needed.
- **Domain crate** holds the orchestrator and handlers (`Box<dyn Handler>` in a registry); **bin crates** are thin runbooks.
- **Lifecycle**: `Drop` as safety net, explicit `close()` that returns the error, closure helpers (`with_session`) for scoped use; clients connect lazily (`OnceLock`).
- **Naming**: Rust-idiomatic types (`SecretProvider`, `VaultClient`, `Warehouse`, `DeployHandler`), `verb_noun` functions (`gather_*`, `prepare_*`, `standardize_*`, `update_or_create_*`); no `*Manager` suffix.

Details: [references/architecture.md](references/architecture.md), [references/data-and-adbc.md](references/data-and-adbc.md), [references/observability.md](references/observability.md).

## Decisions and open items

All decisions the developer made are in [references/decisions.md](references/decisions.md), including what was **assumed** and what is still **open**. When a task touches an open item, ask the developer, then update that file.

## Verification

- [examples/sql_style.rs](examples/sql_style.rs) is std-only and was compiled and run with `rustc 1.99`, edition 2024, with zero warnings.
- Everything in [templates/](templates/) is **unverified**: the first Scaffold run must `cargo check` it and fix the templates if they fail.
- Crate API details (clap, tracing, miette, ADBC, DuckDB) in the references are described from intent. Check current crate docs before relying on a signature.
