# Style guide: code that reads like SQL

The goal: someone who knows SQL but not Rust can read a function top to bottom and understand the flow **from the names and the parameters being called and modified**, without reading comments or docs.

## 1. Clause-per-line pipelines

```rust
let plan = Plan::select(staged_scripts)
    .except(&deployed_script_names)
    .order_by(|script| script.order_number);

let report = Deploy::plan(&plan)
    .on(warehouse.as_ref())
    .on_error(OnError::Continue)
    .run()?;
```

Compare with the version to avoid:

```rust
let mut p = staged.clone();
p.retain(|s| !d.contains(&s.name));
p.sort_by(|a, b| a.order.cmp(&b.order));
let r = run(&p, w, true, false)?;           // what do `true` and `false` mean?
```

Rules:
- **One clause per line**, in the order a reader thinks about it: what, from where, filtered how, ordered how, then the verb.
- **Clause methods are named like SQL/English clauses**: `select`, `except`, `order_by`, `on`, `on_error`, `with_retries`, `into`. Terminal verbs do the work: `run`, `build`, `collect`, `write`.
- **Builders validate at the terminal step** and the error names the missing clause: `"Deploy needs .on(<warehouse>) before .run()"`.
- **A function is a short story**: aim for under about 30 lines. The bin's `main` is under about 100 lines and reads like a runbook (parse, wire, run, report).

## 2. Parameter naming

- A parameter is named for **what it is in the domain**, not its type: `already_deployed`, `target_directory`, `zip_file_path`; never `list`, `data`, `x`, `flag`.
- **No bare booleans** as parameters. Use an enum so the call site reads: `RunMode::Preview` / `RunMode::Apply`, `OnError::Continue`, `Overwrite::Never`.
- **Newtypes for look-alikes**: `ZipPath`, `TargetDir`, `ScriptName`, `RunId`. Two `String` or `PathBuf` parameters side by side is a smell.
- **Three or more parameters, or any optional ones: use a builder** or a struct with named fields. One or two clearly named parameters stay positional.
- Units and meaning in the name when a type can't carry it: `timeout_seconds`, `max_failures`.

## 3. Naming taxonomy

| Role | Pattern | Examples |
|---|---|---|
| Fetch/collect | `gather_*` | `gather_staged_scripts`, `gather_deployed_names` |
| Build up a plan/structure | `prepare_*` | `prepare_plan`, `prepare_target_directory` |
| Normalise input | `standardize_*` | `standardize_connection_details`, `standardize_url` |
| Upsert | `update_or_create_*` | `update_or_create_directory` |
| Act on the world | verb + noun | `extract_zip`, `write_audit_file`, `send_notification` |
| Types | role nouns, Rust-idiomatic | `Warehouse`, `SecretProvider`, `DeployHandler`, `Report`, `AppContext` |
| Internals | private by default; `pub(crate)` when shared inside a crate | |
| Constants | `SCREAMING_SNAKE_CASE` | `DEFAULT_WRAP_WIDTH` |

No `*Manager` suffix. If a type is a facade that owns other things, call it `AppContext`.

## 4. Documentation and comments (minimal)

- One-sentence `//!` at the top of each crate saying what it is for.
- A one-line `///` on a public item **only if the name and signature don't already say it**.
- No parameter-by-parameter docs, no `# Errors` essays; if a function needs them, the name or signature is wrong.
- Comments explain **why** (a workaround, a database quirk, a surprising rule), never what.
- A doctest only where a public kit function has a non-obvious usage worth running in `cargo test`.
- Real teaching lives in the reply to the developer, not in the source.

## 5. Data and logic

- Model batches as **typed records** (`Script`, `WorkItem`) in collections, not nested maps.
- Diff `desired` against `current` as a **set operation**, ideally in SQL (see data-and-adbc.md), then sort deterministically, execute, and collect `succeeded` / `failed` / `not_attempted`.
- Externalise recurring edit rules to TOML/JSON files instead of hard-coding them.

## 6. Errors

- Libraries: `thiserror` enums with messages that name the key, path, or endpoint involved.
- Bins: `miette` for display; boxed on the console, plain in the JSON log.
- Setup/config/auth errors abort immediately. Per-item errors become `Failed` outcomes governed by `OnError`.
- Use `?` for propagation. Don't polish `unwrap` in tests or provably safe spots; do flag it on user-controlled input paths.
- Never return an error as a success value; never log-and-raise in one call.

## 7. Formatting and lint

- `rustfmt` with `max_width = 88`. `clippy -D warnings` in CI. Workspace-level `[workspace.lints]` so every crate inherits.
- Imports grouped: std, third-party, then workspace crates.

## 8. Anti-patterns (Review mode flags these)

| Smell | Fix |
|---|---|
| Boolean/`Option` parameters in sequence | Enum or builder |
| `Arc<Mutex<...>>` shared everywhere | Pass `&AppContext`; share only what must be shared |
| Async without a concurrency need | Make it sync |
| A vendor database crate used directly | Go through the ADBC `Warehouse` port |
| Preview implemented by `if preview { return; }` scattered through code | Swap the adapter at the composition root |
| Hidden global state (`static mut`, env vars read deep inside functions) | Read config once, pass it in |
| Logging that returns errors or errors that log | Separate them |
| Docs repeating the name | Delete them |
| Clever iterator chains over 5 stages | Name intermediate steps |
