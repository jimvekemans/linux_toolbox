# Decisions (decision log)

Source: questionnaire answers plus clarifications, 2026-11-29. This file is the source of truth; if a task changes a decision, update the row and the date.

## Context
- Skill = the developer's **general style for future Rust projects**. First targets: CLI/deploy tools, Airflow/dbt helper binaries, a reusable library of building blocks.
- **Full overhaul** of the earlier Python framework: no Python interop, no PyO3, no port mode.
- Developer's Rust level: tutorial. Audience that runs the tools: a team without Rust, using **prebuilt release binaries** built about once a week.
- **Compile time does not matter.** Heavy dependencies (DuckDB bundled, Arrow) are acceptable.
- Integrations: HashiCorp Vault / Azure Key Vault, Airflow REST API, SingleStore, Snowflake, Databricks, dbt, VaultSpeed, Jira, Google Chat, GitLab.

## Decisions

| Topic | Decision | Notes |
|---|---|---|
| Crates | Many small crates, shared via Git dependency | `kit-*` |
| Vendor adapters | Cargo features | One feature per vendor |
| Wiring | Explicit builder + `&AppContext` | No global registry |
| Boundaries | `Arc<dyn Trait>`; context also exposes concrete types | |
| Naming | Rust-idiomatic, `verb_noun` functions, no `*Manager` | Names must read like SQL clauses (see style guide) |
| Async | **Sync by default**; tokio only if the project needs concurrent I/O | Supersedes earlier "tokio" answer |
| Cleanup | `Drop` + explicit `close()` + closure helpers | If async is used: `close().await`, `Drop` spawns as fallback and logs a warning |
| Connect | Lazy (`OnceLock`) | |
| Database access | **All connectors via ADBC**; no ODBC, no per-vendor clients | SingleStore ADBC driver is already validated in the Rust dbt v2 adapter |
| Worklists | Embedded DuckDB / SQL over Arrow | SQL kept in `.sql` files, `include_str!` |
| Preview | **Write would-be-executed SQL to a `.sql` file**; reads allowed, writes never | Supersedes "transaction + rollback" |
| Preview file location | Default `<project_home>/logs/preview/<run-id>.sql`; override `--preview-file` | Developer doesn't mind where |
| Config layering | Lightweight, small code. Defaults < config file < Vault < .env < env vars < CLI | Env vars and TOML/JSON/YAML allowed; must be documented in `--help` |
| `--explain-config` | Nice-to-have: build only if it stays small | Hand-rolled layering gives it nearly free |
| Aliases | serde aliases + case-insensitive keys; unknown keys preserved | |
| Secrets | `secrecy::SecretString` everywhere | |
| Errors | `thiserror` in libraries, `miette` in bins | Boxed console output, plain JSON log |
| Failure policy | `OnError` enum with per-handler overrides | |
| Audit | JSON audit file + `--retry-failed <audit-file>` | CSV not wanted |
| State safety | Runtime checks (no typestate by default) | Plan objects are fine |
| Handlers | `Box<dyn Handler>` registry | |
| Rule files | TOML and JSON; load-time validation naming the rule; `--explain-rules` | Keep small |
| Logging | Own `log()` facade over `tracing`; console + JSON lines | |
| Console | Coloured status lines, boxed panels, startup ASCII banner, plain when piped or `NO_COLOR` | Progress via `indicatif` |
| CLI | Subcommands + global flags; **multi-level `--help`** guiding through all options | |
| Forgiving input | On by default, every auto-fix is logged | |
| Call style | Clearly named parameters; builder for 3+ params; enums instead of bools | |
| Docs | **Minimal**: the code reads like SQL | |
| Tests | Unit tests + doctests, hand-written fakes; every public fn in kit crates has a test | |
| Lint | `clippy -D warnings` in CI | |
| Strictness | Balanced | |
| `unsafe` | Allowed with a justification comment | |
| Toolchain | Edition 2024, latest stable, devcontainer | |
| Build workflow | Crates, then dummy logic, then per-crate tests + logic, then iterate, then happy-flow runs, then break-it runs | See build-order.md |
| Skill modes | Plan, Scaffold, Add, Review | |
| Assertiveness | Push back once when a choice makes the code worse, then comply | |
| Teaching | Python analogies for new Rust concepts | |
| Trigger | Any Rust project | |

## Assumed (not explicitly chosen; change if wrong)
- `rustfmt` on save with `max_width = 88` (previous Black habit). Not selected, but zero-config.
- Failed inputs are kept in place by default (retry needs them). Not enforced as a hard rule.
- Lifecycle narration (init/enter/exit logs) is **off by default**; only errors, progress, and explicit events are logged.
- Blocking HTTP client (`ureq`-style) for Airflow/Jira/Google Chat/GitLab when sync.
- Transactions are not relied on for correctness (DDL auto-commits in MySQL-protocol databases).
- Unwrap policy: not enforced by lint. Review flags `unwrap` only on user-controlled input paths.
- Exit codes: 0 success, 1 setup/config error, 2 usage error, 3 batch finished with failures, 130 interrupted.

## Open (ask when a task touches them)
- What identifies "the same item" when diffing desired vs current state (script name? path? content hash?).
- Existing Rust code or crates the skill should follow (other than the dbt v2 adapter).
- Pet peeves the skill must never do.
- The one thing from the Python style the developer refuses to give up.
- Anything the original analysis got wrong about the developer.
- Exact `plan` mode output format the developer prefers (this skill defaults to the format in build-order.md).
