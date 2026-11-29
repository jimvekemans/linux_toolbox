# Architecture

## Three layers

```
bins/            thin runbooks (~100 lines): parse flags, wire context, run verbs, report
domains/         orchestrator + handlers (business rules, plans)
crates/kit-*     vendor-agnostic building blocks, shared across projects via Git dependency
```

## Kit crates

| Crate | Responsibility | Key public items (names only) | Depends on |
|---|---|---|---|
| `kit-log` | `log()` facade over `tracing`; console sink (colour, panels, banner, wrap at 88, plain when piped/`NO_COLOR`); JSON-lines sink | `init`, `info`, `warn`, `error`, `panel`, `banner`, `progress` | none |
| `kit-config` | Layered config, alias normalisation, provenance | `Config::resolve`, `Source`, `explain` | `kit-log` |
| `kit-secrets` | `SecretProvider` port; env/.env/file adapters; Vault/Azure behind features | `SecretProvider`, `EnvSecrets`, `VaultSecrets` | `kit-log` |
| `kit-db` | `Warehouse` port over ADBC; `PreviewWarehouse` that records writes to a `.sql` file | `Warehouse`, `AdbcWarehouse`, `PreviewWarehouse`, `ConnectionDetails` | `kit-log`, `kit-secrets` |
| `kit-plan` | Worklist and diff in SQL (DuckDB over Arrow) | `Plan`, `Plan::select`, `except`, `order_by` | `kit-db` |
| `kit-rules` | Externalised regex rewrite rules (TOML/JSON), load-time validation, `explain` | `RuleSet`, `Rule`, `apply` | `kit-log` |
| `kit-outcome` | Outcomes, `OnError`, `Report`, JSON audit file, retry-from-audit | `Outcome`, `OnError`, `Report`, `write_audit_file`, `read_audit_file` | `kit-log` |
| `kit-process` | Run external commands, capture output, explicit env | `Command`, `run` | `kit-log` |
| `kit-integrations` | HTTP clients behind ports: Airflow, Jira (`IssueTracker`), Google Chat (`Notifier`), GitLab (`CodeHost`). One feature each | `Notifier`, `IssueTracker`, `AirflowClient` | `kit-log`, `kit-secrets` |
| `kit-cli` | Global flags, multi-level help, help topics, exit codes | `GlobalArgs`, `HelpTopic`, `ExitCode` | `kit-config`, `kit-log` |
| `kit-app` | `AppContext` and its builder; the composition root helpers | `AppContext`, `AppContextBuilder` | all of the above |

Start with the crates a project needs; do not create all of them up front. A crate earns its place when a second project or a second adapter needs it.

## Composition root

```rust
let context = AppContext::builder()
    .config(config)
    .secrets(secrets)          // Arc<dyn SecretProvider>
    .warehouse(warehouse)      // Arc<dyn Warehouse>, preview swaps this one line
    .notifier(notifier)        // optional
    .build()?;                 // error names the missing piece

Deploy::plan(&plan).on(context.warehouse()).run()?;
```

- Only `main` (or a `bootstrap` function it calls) chooses concrete adapters.
- `AppContext` exposes trait objects, plus accessors for concrete types where vendor-specific calls are needed.
- Handlers take `&AppContext`. Nothing reads environment variables or globals after config is resolved.

## Handlers

```rust
trait DeployHandler {
    fn kind(&self) -> ArtifactKind;
    fn prepare(&self, context: &AppContext) -> Result<Vec<WorkItem>, SetupError>;
    fn execute(&self, item: &WorkItem, context: &AppContext) -> Outcome;
}
// registry: Vec<Box<dyn DeployHandler>>, one handler per artifact variant
```

- Handlers are standalone types that implement the trait and receive the context. They never inherit from or wrap the orchestrator.
- The orchestrator owns shared metadata and rules; handlers own variant-specific logic.
- A handler may override the global `OnError` policy via `fn on_error(&self) -> Option<OnError>`.

## Lifecycle

- `Drop` is the safety net and must never panic; it logs failures.
- Anything that can fail at cleanup has an explicit `close(self) -> Result<(), E>`.
- Scoped use: `vault.with_session("approle", |session| { ... })?`.
- Clients are lazy: constructing validates config cheaply; connecting happens on first use (`OnceLock`) and is cached for the scope.
- Async projects only: `async fn close(self)` is the documented path; `Drop` spawns cleanup as a fallback and logs a warning that `close()` was forgotten.

## Features

```toml
[features]
default = []
singlestore = []     # ADBC driver names/options for SingleStore
databricks  = []
snowflake   = []
postgres    = []
vault       = ["dep:..."]
azure-keyvault = ["dep:..."]
jira        = ["dep:..."]
google-chat = ["dep:..."]
gitlab      = ["dep:..."]
```

Compile time does not matter, so releases may enable everything; features exist to keep boundaries clean, not to save build time.

## Sync vs async

Default sync (blocking). Reach for async only on a clear need, and then keep it contained: a single runtime created in `main`, async confined to the crates that need it (`kit-integrations`), blocking facades for everything else.
