//! Thin entry point: parse flags, wire the context, run the verb, report.
//! Sketch: needs clap (derive), miette, and the workspace kit crates. Not yet compiled.

use clap::{Parser, Subcommand};

#[derive(Parser)]
#[command(
    name = "{{tool_name}}",
    about = "{{one_paragraph_purpose}}",
    after_long_help = "EXAMPLES:\n  {{tool_name}} deploy --preview\n  {{tool_name}} deploy --files release.zip\n  {{tool_name}} help config\n\nMore: {{tool_name}} help <topic>   (topics: config, env, secrets, preview, rules, audit, exit-codes, examples, troubleshooting)"
)]
struct Cli {
    /// Project root; config/, logs/, staging/, deployed/ are inferred from it
    #[arg(long, env = "{{APP}}_PROJECT_HOME", global = true)]
    project_home: Option<std::path::PathBuf>,

    /// Write the SQL that would be executed to a .sql file instead of running it
    #[arg(long, env = "{{APP}}_PREVIEW", global = true)]
    preview: bool,

    /// Where to write the preview .sql file (default: <project_home>/logs/preview/<run-id>.sql)
    #[arg(long, env = "{{APP}}_PREVIEW_FILE", global = true)]
    preview_file: Option<std::path::PathBuf>,

    /// More detail (repeat for more)
    #[arg(short, long, action = clap::ArgAction::Count, global = true)]
    verbose: u8,

    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Deploy staged scripts (use --preview to only write the SQL)
    Deploy,
    /// Re-run only the failed items of a previous run
    Retry { audit_file: std::path::PathBuf },
    /// Show where every configuration value comes from
    ExplainConfig,
    /// Check that config, secrets, and connections are usable
    Doctor,
    /// Long-form help on a topic, e.g. `help config`
    Help { topic: Option<String> },
}

fn main() -> miette::Result<()> {
    let cli = Cli::parse();
    // 1. resolve config (Defaults < file < Vault < .env < env < CLI)
    // 2. init logging (console + JSON lines)
    // 3. build AppContext (preview swaps the warehouse here, nowhere else)
    // 4. run the chosen command
    // 5. write audit file, print summary panel, return the exit code
    let _ = cli;
    Ok(())
}
