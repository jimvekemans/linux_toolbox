# Observability: one facade, two sinks

## Facade (`kit-log`)

One import everywhere. The facade only **observes**: it never returns errors to callers as control flow and never panics.

```rust
kit_log::init(LogSettings::from(&config))?;   // once, in main
kit_log::info("deploying", &[("script", name), ("order", order)]);
kit_log::warn("auto-added https:// to host", &[("host", host)]);
kit_log::panel("Failed statement", &rows);    // boxed panel on the console
```

Built on `tracing` with two layers.

## Console sink (human)

- Coloured status lines with a symbol per level; compact by default, more detail with `-v`.
- **Boxed panels** (Unicode box drawing) for: startup parameters, external commands, failing statements, preview file location, end-of-run summary.
- Terminal-width wrapping at **88** columns by default (configurable).
- Startup **ASCII banner** (shown for interactive runs, hidden with `--quiet` or when piped).
- **Plain output** (no colour, no boxes, no banner) when stdout is not a TTY or `NO_COLOR` is set.
- Progress bar/spinner (`indicatif`) for long loops, hidden when not a TTY.

Failure panel example:

```
┌─ FAILED ─────────────────────────────────────────────────────────┐
│ script : staging/create_hub_customer.sql                         │
│ order  : 12                                                      │
│ reason : syntax error near 'FORM'                                │
│ policy : continue (3 of 5 failures allowed)                      │
└──────────────────────────────────────────────────────────────────┘
```

## Machine sink (JSON lines)

- One JSON object per event in `<project_home>/logs/<run-id>.jsonl`, written as the run proceeds (survives crashes).
- Fields: `timestamp` (RFC 3339), `level`, `message`, `fields` (object), `run_id`, `crate`.
- Secrets are never written; values of type `SecretString` print as `"***"`.

## Audit file (failures)

Written at the end of any run with failures (and for retry): `<project_home>/logs/<run-id>.audit.json`.

```json
{
  "run_id": "2026-11-29T10-14-03",
  "tool": "deploy",
  "mode": "apply",
  "started": "2026-11-29T10:14:03Z",
  "summary": { "succeeded": 40, "failed": 2, "not_attempted": 0 },
  "failed": [
    {
      "item": "staging/create_hub_customer.sql",
      "order": 12,
      "statement": "CREATE TABLE ...",
      "reason": "syntax error near 'FORM'"
    }
  ]
}
```

`tool retry --from <audit-file>` (or `--retry-failed <audit-file>` on the main command) re-runs only the `failed` items. The failed input files stay where they are by default.

## What gets logged by default

- Errors and warnings always.
- Auto-fixes by forgiving input (so nothing silent).
- Progress and a summary at the end.
- Preview file location.
- **Not by default:** lifecycle narration (init/enter/exit). Available with `-vv` for debugging.
- Config provenance only via `explain-config` (secrets redacted).
