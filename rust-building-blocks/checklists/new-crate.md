# New crate / new building block checklist

Follow in order. Do not skip ahead.

- [ ] **Need:** a second project or a second adapter needs this, or it is a domain crate. If not, add a module to an existing crate instead.
- [ ] **Name:** `kit-<noun>`; one-sentence `//!` saying what it is for.
- [ ] **Edges:** list its dependencies; no cycles; vendor details only behind features.
- [ ] **Phase 1:** crate exists, `cargo check --workspace` passes.
- [ ] **Phase 2:** public types and function signatures written, SQL-readable names, parameters named for the domain, enums instead of bools; bodies are marked dummy; workspace still compiles; clippy clean.
- [ ] **Port or concrete?** If it talks to the outside world, define a trait (the port) and a hand-written fake in a `testing` module.
- [ ] **Spec:** per public function, inputs, output, errors, one example (a few lines).
- [ ] **Phase 3 tests:** at least one test per public function plus the spec's error cases; sentence-style names; run them and confirm they fail against the dummy.
- [ ] **Implement** until the crate's tests pass; clippy `-D warnings` clean.
- [ ] **Errors:** `thiserror` enum whose messages name the key/path/endpoint.
- [ ] **Logging:** uses the `kit-log` facade only; secrets are `SecretString`.
- [ ] **Flags/config:** any new flag has a CLI name, env var, config key, default, and help text; the help contract test passes.
- [ ] **Lifecycle:** if it holds a connection or session: lazy connect, `close()`, `Drop` that never panics.
- [ ] **Preview:** if it writes anything, it routes writes through `Warehouse::execute` (or another recordable port) so preview captures them.
- [ ] **Decisions:** anything new decided goes into `references/decisions.md`.
