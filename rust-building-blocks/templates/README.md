# Templates (unverified)

None of these files has been built yet. On the first Scaffold run:

1. Copy `workspace/` to the new project root and adapt the member list.
2. Create each crate from `kit-crate/` (replace `{{crate_name}}` and `{{one_sentence}}`).
3. Add dependencies with `cargo add -p <crate> <dependency>` so Cargo picks current versions. No versions are pinned in these templates on purpose.
4. Run `cargo check --workspace`, `cargo clippy --workspace -- -D warnings`, `cargo fmt --check`.
5. If a template fails, fix the template here as well, not only the generated project.

Files:
- `workspace/Cargo.toml`: workspace, shared lints, edition 2024.
- `workspace/rust-toolchain.toml`, `workspace/rustfmt.toml`
- `workspace/.gitlab-ci.yml`: fmt, clippy, test, and a release-binary job.
- `workspace/.devcontainer/devcontainer.json`
- `kit-crate/Cargo.toml`, `kit-crate/src/lib.rs`: stub with a dummy function and a (deliberately failing) spec test.
- `bin/main.rs`: thin runbook entry point with multi-level help.
- `help/topic-example.md`: shape of a `tool help <topic>` page.
