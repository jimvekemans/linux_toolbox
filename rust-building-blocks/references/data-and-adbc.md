# Data access: ADBC, Arrow, DuckDB

## All databases through ADBC

One port, one adapter:

```rust
pub trait Warehouse: Send + Sync {
    fn query(&self, sql: &str) -> Result<RecordBatches, DbError>;   // reads only
    fn execute(&self, sql: &str) -> Result<(), DbError>;            // anything that can write
}
```

- `AdbcWarehouse` implements it over an ADBC connection. SingleStore, Databricks, Snowflake, Postgres differ only in **driver name, connection URI, and options**, which live in `ConnectionDetails` (normalised once at the edge from aliases such as `host`/`server`/`url`).
- Do not add vendor-specific client crates or ODBC. If a vendor has no ADBC driver, raise it with the developer before choosing anything else.
- **How the SingleStore driver is loaded:** copy the approach from the existing Rust dbt v2 adapter. That adapter already validated the SingleStore ADBC driver; do not guess the crate API from memory. Ask the developer for the adapter's path or repo if it is not in the workspace.
- Query results are Arrow record batches. Convert to typed Rust records only at the edge of a domain function.

## The `query` / `execute` split is load-bearing

Preview mode depends on it:
- `query` is for reads (state lookups such as "which scripts are deployed").
- `execute` is for everything that could change state, including DDL.
- Never run a mutating statement through `query`. A test in `kit-db` must assert that `PreviewWarehouse` records `execute` calls and passes `query` calls through.

## Preview as an adapter swap

```rust
let warehouse: Arc<dyn Warehouse> = match run_mode {
    RunMode::Apply   => adbc_warehouse,
    RunMode::Preview => Arc::new(PreviewWarehouse::new(adbc_warehouse, preview_file)),
};
```

The compiled reference is [../examples/sql_style.rs](../examples/sql_style.rs). It simplifies `query` to return a list of names instead of Arrow batches; the read/write split and the adapter swap are exactly as described here. Output format of the `.sql` file:

```sql
-- Preview: statements that WOULD be executed. Nothing was run.
-- run-id: 2026-11-29T10-14-03  tool: deploy  target: singlestore://prod-host/db

-- [1/42] order=1 layer=staging script=create_hub_customer.sql
CREATE TABLE ...;

-- [2/42] order=2 layer=staging script=create_hub_order.sql
...;
```

- Plain SQL with `;` terminators so DBeaver can import and run it.
- No `BEGIN`/`COMMIT`. Do not rely on transactions: DDL auto-commits in MySQL-protocol databases like SingleStore.
- The path is printed in a boxed panel at the end of the run.

## Worklists in SQL (DuckDB over Arrow)

The diff of desired vs current state is a set operation; express it as SQL so the code reads like what it does.

```rust
let plan = Plan::select(staged_scripts)          // loads rows into an in-memory DuckDB table
    .except(&deployed_script_names)              // anti-join on the item key
    .order_by(|script| script.order_number);     // deterministic sort
```

Behind the scenes `kit-plan` keeps its SQL in files (`sql/except_deployed.sql`, loaded with `include_str!`) with named columns, not string-built queries:

```sql
SELECT staged.*
FROM staged
LEFT JOIN deployed USING (script_name)
WHERE deployed.script_name IS NULL
ORDER BY staged.order_number;
```

- Derived columns (`ORDER_NUMBER`, `LAYER`, `QUERY_TYPE_CODE`) come from **filename conventions via regex**, computed once when items are created.
- The **item key** (what makes two items "the same") is an open decision; ask the developer, then record it in decisions.md. Default proposal: normalised script name, with a content hash as a second column to detect changed content.
- Keep worklist code free of vendor details: it receives Arrow batches from `Warehouse::query`.

## Transactions and errors

- Per-item failure policy is `OnError`, not database transactions.
- Statement errors are recorded as `Outcome::Failed { item, statement, reason }`; the failing statement is shown in a boxed panel and stored in the audit file.
