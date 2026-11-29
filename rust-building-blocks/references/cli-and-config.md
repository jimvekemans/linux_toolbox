# CLI, multi-level help, and configuration

## Command shape

Subcommands with shared global flags (`clap` derive):

```
tool [GLOBAL FLAGS] <command> [ARGS]

Global flags:  --project-home <dir>  --config <file>  --preview  --preview-file <file>
               --verbose (-v, repeatable)  --log-format <pretty|json>  --no-color  --help
Commands:      deploy | plan | retry | explain-config | doctor | help <topic>
```

Not every tool has every command; every tool has `help`, `doctor`, and the global flags.

## Multi-level `--help` (hard rule)

An end user who has never seen the tool must be able to learn every option from the tool itself.

| Level | How | Shows |
|---|---|---|
| 1 | `tool --help` | One-paragraph purpose, the command list, global flags, 3 copy-pasteable examples, and a pointer to `tool help <topic>` |
| 2 | `tool <command> --help` | Every flag and argument of the command, its env var, its config key, its default, and an example |
| 3 | `tool help <topic>` | Longer guides, one per topic (see below) |

Topics (embedded markdown via `include_str!`, written in plain language): `config`, `env`, `secrets`, `preview`, `rules`, `audit`, `exit-codes`, `examples`, `troubleshooting`. `tool help` with no topic lists them.

Rules:
- **Every flag has three names**: CLI flag, env var (`<APP>_<NAME>`), config key. Help shows all three.
- Help text is written once, in the flag's definition, and reused for levels 1 and 2 and for the generated `env`/`config` topics, so documentation cannot drift.
- Error messages for bad usage end with `Try: tool <command> --help` and, where relevant, `tool help <topic>`.
- **Contract test:** iterate every flag/env var/config key from the definitions and assert it appears in the corresponding help output. Adding a flag without help text fails the build.
- Help is plain text when piped or when `NO_COLOR` is set.

## Exit codes (documented in `tool help exit-codes`)

| Code | Meaning |
|---|---|
| 0 | Success (preview run included) |
| 1 | Setup/config/auth error; nothing was attempted |
| 2 | Usage error (bad flags) |
| 3 | Batch finished with one or more failed items; audit file written |
| 130 | Interrupted |

## Configuration layering

Precedence, lowest to highest:

```
Defaults  <  config file  <  Vault (optional)  <  .env  <  environment variables  <  CLI flags
```

- Config file format by extension: `.toml` (default, recommended), `.json`; `.yaml` only behind a feature if the developer wants it.
- Env vars: `<APP>_<KEY>` in upper snake case, e.g. `DEPLOY_WAREHOUSE_HOST`. Documented in `tool help env` (generated from the flag definitions).
- Convention over configuration: everything is inferred from `project_home` (`config/`, `logs/`, `staging/`, `deployed/`, `.devcontainer/.env`) with explicit overrides.
- Keys are **case-insensitive** and accept aliases (`host`/`server`/`url`, `pass`/`password`/`pwd`, `db`/`dbname`/`database`) via `serde` aliases; unknown keys are preserved in an `extras` map and logged at debug level.
- Secrets are `SecretString` from the moment they are read; they never appear in logs, help, or `explain-config`.

### Keep it lightweight

- Prefer a small hand-rolled resolver (about 60–100 lines) over a config framework: a `Source` enum (`Default < File < Vault < DotEnv < Env < Cli`) deriving `Ord`, and a map of `key -> (value, Source)` where a layer overwrites only if its source ranks equal or higher. This gives provenance for free.
- The `config` crate is acceptable if a project already uses it, but it doesn't track which layer a value came from; an `--explain-config` on top then needs a wrapper.
- **`explain-config` is a nice-to-have:** implement only if it stays small (rule of thumb: under about 50 extra lines). Output: key, value (secrets redacted), source layer.
- `--explain-rules` follows the same rule.

## Preview run

`--preview` (global flag) swaps the warehouse for `PreviewWarehouse`. Reads still happen; every write is appended to a `.sql` file. Default path `<project_home>/logs/preview/<run-id>.sql`; override with `--preview-file`. At the end a boxed panel prints the path, the statement count, and a reminder that nothing was executed. Exit code 0 even if a statement would fail on a real run (preview cannot know).

## Forgiving behaviour

Forgiving by default; **each auto-fix is logged** at info level so nothing is silent:
- `https://` auto-prefixed on URLs, whitespace and trailing slashes trimmed.
- Paths normalised; `~` expanded.
- Release `.zip` auto-discovered when `--files` is omitted (log which file was chosen, and refuse if more than one candidate matches).
- Alias keys mapped to canonical names.
