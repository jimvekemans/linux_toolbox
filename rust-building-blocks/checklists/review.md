# Review checklist

Report as **must fix** (hard rules), **should fix** (style), **consider** (idiom). Quote the line, show the corrected version in house style, one sentence of reason. Add a Python analogy when a Rust concept is new to the developer.

## Must fix (hard rules)
- [ ] Code does not read like SQL: unclear flow, bare boolean parameters, positional soup, cryptic names.
- [ ] Async used without a concurrent-I/O need.
- [ ] Database access that bypasses ADBC / the `Warehouse` port (vendor client crates, ODBC).
- [ ] Preview not implemented as an adapter swap, or a mutating statement goes through `query`, or preview writes to the database.
- [ ] A flag, env var, or config key missing from `--help` (or the help contract test is missing).
- [ ] Config/auth/wiring errors that don't abort with a message naming the key/path/endpoint.
- [ ] Logging that raises, or errors that log instead of returning.
- [ ] Secrets as plain `String`, or printed in logs/help/explain output.
- [ ] Lifecycle: `Drop` that can panic; fallible cleanup without a `close()`.
- [ ] A kit crate public function with no test.

## Should fix (style)
- [ ] Docs that repeat the name; docs on parameters that are already clearly named.
- [ ] Function over about 30 lines, or a `main` over about 100.
- [ ] Look-alike parameters without newtypes; 3+ parameters without a builder.
- [ ] Naming off-taxonomy (`get_*` instead of `gather_*`, `*Manager` suffix).
- [ ] Hand-rolled worklist loops where a SQL diff would read better.
- [ ] Rules hard-coded that belong in a TOML/JSON rule file.
- [ ] Forgiving behaviour applied silently (must be logged).
- [ ] Missing `OnError` handling, or failures not written to the audit file.
- [ ] Hidden global state or env reads outside config resolution.
- [ ] Heavy abstraction where a small function would do.

## Consider (idiom)
- [ ] `unwrap`/`expect` on user-controlled input (not enforced elsewhere).
- [ ] Unnecessary `clone`, `Arc<Mutex<_>>`, or lifetimes in a public API.
- [ ] Missing `#[derive]`s (`Debug`, `Clone`, `PartialEq`) that tests would use.
- [ ] A lint allowed without a reason comment; `unsafe` without a `// SAFETY:` justification.

## Process checks
- [ ] Build order respected: crate exists, then dummies, then tests per crate, then logic.
- [ ] Happy-flow and break-it reports exist before calling the work done.
- [ ] `references/decisions.md` updated if a decision changed.
