//! Reference example of the house style: code that reads almost like SQL.
//! std-only, sync, one file. Compiled with rustc 1.99; see "Verification" in SKILL.md.
//!
//! Shows four things the skill relies on:
//!   1. Fluent, clause-per-line pipelines (`select` / `except` / `order_by`).
//!   2. Preview mode as an adapter swap: reads pass through, writes go to a .sql file.
//!   3. Failure policy as an enum, outcomes as a structured report.
//!   4. A thin entry point that reads like a runbook.

use std::fmt;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

// ───────────────────────── domain types ─────────────────────────

#[derive(Debug, Clone, PartialEq)]
pub struct Script {
    pub name: String,
    pub order_number: u32,
    pub sql: String,
}

#[derive(Debug)]
pub struct DbError(pub String);
impl fmt::Display for DbError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.0)
    }
}

impl std::error::Error for DbError {} // real code: #[derive(thiserror::Error)]

// ───────────────────────── the port ─────────────────────────
// `query` only reads. `execute` may write. Preview mode relies on this split.

pub trait Warehouse: Send + Sync {
    fn query_names(&self, sql: &str) -> Result<Vec<String>, DbError>;
    fn execute(&self, sql: &str) -> Result<(), DbError>;
}

/// Stand-in for the ADBC-backed client.
pub struct FakeWarehouse {
    pub deployed: Vec<String>,
}
impl Warehouse for FakeWarehouse {
    fn query_names(&self, _sql: &str) -> Result<Vec<String>, DbError> {
        Ok(self.deployed.clone())
    }
    fn execute(&self, sql: &str) -> Result<(), DbError> {
        if sql.contains("BROKEN") {
            Err(DbError("syntax error near BROKEN".into()))
        } else {
            Ok(())
        }
    }
}

// ───────────────────────── preview = adapter swap ─────────────────────────

/// Passes reads to the real warehouse; records writes instead of running them.
pub struct PreviewWarehouse {
    reads_from: Arc<dyn Warehouse>,
    recorded: Mutex<Vec<String>>,
    target_file: PathBuf,
}
impl PreviewWarehouse {
    pub fn new(reads_from: Arc<dyn Warehouse>, target_file: impl Into<PathBuf>) -> Self {
        Self { reads_from, recorded: Mutex::new(vec![]), target_file: target_file.into() }
    }
    pub fn write_sql_file(&self) -> std::io::Result<&Path> {
        let statements = self.recorded.lock().unwrap();
        let mut text = String::from("-- Preview: statements that WOULD be executed. Nothing was run.\n");
        for (position, statement) in statements.iter().enumerate() {
            text.push_str(&format!("\n-- [{}/{}]\n{};\n", position + 1, statements.len(), statement.trim_end_matches(';')));
        }
        fs::write(&self.target_file, text)?;
        Ok(&self.target_file)
    }
}
impl Warehouse for PreviewWarehouse {
    fn query_names(&self, sql: &str) -> Result<Vec<String>, DbError> {
        self.reads_from.query_names(sql)
    }
    fn execute(&self, sql: &str) -> Result<(), DbError> {
        self.recorded.lock().unwrap().push(sql.to_string());
        Ok(())
    }
}

// ───────────────────────── plan: reads like a query ─────────────────────────

pub struct Plan {
    scripts: Vec<Script>,
}
impl Plan {
    pub fn select(scripts: Vec<Script>) -> Self {
        Self { scripts }
    }
    pub fn except(mut self, already_deployed: &[String]) -> Self {
        self.scripts.retain(|script| !already_deployed.contains(&script.name));
        self
    }
    pub fn order_by<K: Ord>(mut self, key: impl Fn(&Script) -> K) -> Self {
        self.scripts.sort_by_key(|script| key(script));
        self
    }
    pub fn scripts(&self) -> &[Script] {
        &self.scripts
    }
}

// ───────────────────────── run: failure policy + report ─────────────────────────

#[derive(Debug, Clone, Copy)]
pub enum OnError {
    Abort,
    Continue,
    ContinueUpTo(usize),
}

#[derive(Default, Debug)]
pub struct Report {
    pub succeeded: Vec<String>,
    pub failed: Vec<(String, String)>,
    pub not_attempted: Vec<String>,
}

pub struct Deploy<'a> {
    plan: &'a Plan,
    warehouse: Option<&'a dyn Warehouse>,
    on_error: OnError,
}
impl<'a> Deploy<'a> {
    pub fn plan(plan: &'a Plan) -> Self {
        Self { plan, warehouse: None, on_error: OnError::Abort }
    }
    pub fn on(mut self, warehouse: &'a dyn Warehouse) -> Self {
        self.warehouse = Some(warehouse);
        self
    }
    pub fn on_error(mut self, policy: OnError) -> Self {
        self.on_error = policy;
        self
    }
    pub fn run(self) -> Result<Report, &'static str> {
        let warehouse = self.warehouse.ok_or("Deploy needs .on(<warehouse>) before .run()")?;
        let mut report = Report::default();
        let mut stopped = false;
        for script in self.plan.scripts() {
            if stopped {
                report.not_attempted.push(script.name.clone());
                continue;
            }
            match warehouse.execute(&script.sql) {
                Ok(()) => report.succeeded.push(script.name.clone()),
                Err(error) => {
                    report.failed.push((script.name.clone(), error.to_string()));
                    stopped = match self.on_error {
                        OnError::Abort => true,
                        OnError::Continue => false,
                        OnError::ContinueUpTo(limit) => report.failed.len() > limit,
                    };
                }
            }
        }
        Ok(report)
    }
}

// ───────────────────────── entry point reads like a runbook ─────────────────────────

fn run(preview: bool, preview_file: &Path) -> Result<Report, Box<dyn std::error::Error>> {
    let real: Arc<dyn Warehouse> = Arc::new(FakeWarehouse { deployed: vec!["create_a".into()] });
    let preview_warehouse = Arc::new(PreviewWarehouse::new(real.clone(), preview_file));
    let warehouse: Arc<dyn Warehouse> = if preview { preview_warehouse.clone() } else { real };

    let staged = vec![
        Script { name: "create_b".into(), order_number: 2, sql: "CREATE TABLE b (id INT)".into() },
        Script { name: "create_a".into(), order_number: 1, sql: "CREATE TABLE a (id INT)".into() },
        Script { name: "create_c".into(), order_number: 3, sql: "BROKEN STATEMENT".into() },
        Script { name: "create_d".into(), order_number: 4, sql: "CREATE TABLE d (id INT)".into() },
    ];
    let deployed_names = warehouse.query_names("SELECT script_name FROM deployed_scripts")?;

    let plan = Plan::select(staged)
        .except(&deployed_names)
        .order_by(|script| script.order_number);

    let report = Deploy::plan(&plan)
        .on(warehouse.as_ref())
        .on_error(OnError::Continue)
        .run()?;

    if preview {
        preview_warehouse.write_sql_file()?;
    }
    Ok(report)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let preview_file = std::env::temp_dir().join("sql_style_preview.sql");
    let previewed = run(true, &preview_file)?;
    assert_eq!(previewed.succeeded, ["create_b", "create_c", "create_d"]); // nothing really ran
    let text = fs::read_to_string(&preview_file)?;
    assert!(text.contains("-- [1/3]") && text.contains("CREATE TABLE b (id INT);"));
    assert!(!text.contains("create_a"), "already-deployed script must not be planned");

    let applied = run(false, &preview_file)?;
    assert_eq!(applied.succeeded, ["create_b", "create_d"]);
    assert_eq!(applied.failed.len(), 1);
    println!("sql_style example OK; preview file: {}", preview_file.display());
    Ok(())
}
