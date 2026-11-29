# Python to Rust: teaching analogies

Use these when a concept first appears in a conversation. Keep it to 1–3 lines, then continue. The developer writes Python fluently, knows tutorial-level Rust, and has a data-engineering background.

## Core language

| In Python you... | In Rust | One-line explanation |
|---|---|---|
| `class Foo:` with `__init__` | `struct Foo { ... }` + `impl Foo { fn new(...) }` | Data and behaviour are declared separately. |
| `self.x = y` mutating | `&mut self` method | `&mut` means "I need exclusive permission to change this". |
| Pass an object and keep using it | Pass `&value` | `&` is a read-only loan; the owner still has it. |
| Pass an object and not use it again | Pass `value` (move) | After a move the old name is gone, like `del`. |
| `copy.deepcopy(x)` | `x.clone()` | Explicit, so you see where data is duplicated. |
| `str` | `String` (owned) / `&str` (borrowed view) | Use `&str` in parameters, `String` when you store it. |
| `None` / `Optional[T]` | `Option<T>` | The compiler forces you to handle the missing case. |
| `try/except` | `Result<T, E>` and `?` | Errors are return values; `?` means "return the error to my caller". |
| `raise ValueError(...)` | `return Err(MyError::...)` | Errors are typed enums (`thiserror`). |
| `with open(...) as f:` | A value that implements `Drop`, or a closure scope | Cleanup runs when the value goes out of scope. |
| `abc.ABC` + subclasses | `trait` + `impl Trait for Type` | A trait is a promise of methods, no inheritance. |
| Duck typing | `Arc<dyn Trait>` | "Any value that keeps this promise", chosen once in `main`. |
| `import x as y` to swap a vendor | Choosing the concrete type when building `AppContext` | One wiring place instead of an import alias. |
| `@property` with cached value | `OnceLock` | Computed on first access, then remembered. |
| `**kwargs` / keyword arguments | Builder (`.on(...).on_error(...)`) | Each method call is a named argument. |
| `if flag:` with a bool param | An `enum` | `RunMode::Preview` reads better than `True`. |
| `list comprehension` | `.iter().filter().map().collect()` | Same idea; each stage is a step. |
| `dict` of known keys | `struct` | Fields are checked at compile time. |
| `dict` of unknown keys | `HashMap<String, V>` | |
| `pandas.merge(...how="left")` | A SQL join in DuckDB | We keep SQL as SQL. |
| `os.environ` | Config layer, read once in `main` | Not read deep in the code. |
| `logging.getLogger` | `kit_log::info(...)` | One facade for everything. |
| `pytest` fixtures | Helper functions + hand-written fakes in a `testing` module | |
| `pip install` / `requirements.txt` | `cargo add` / `Cargo.toml` | Versions are locked in `Cargo.lock`. |
| Type hints | Types are mandatory and checked at compile time | The compiler is a very strict reviewer. |
| `__enter__` / `__exit__` | `Drop` | `Drop` can't return an error, so we also offer `close()`. |
| GIL / threads | `Send + Sync` bounds | Marks what is safe to share across threads. |
| `async def` | `async fn` + a runtime (tokio) | Only used when there is real concurrent I/O. |

## Rust-specific ideas worth a short explanation

- **Ownership:** every value has exactly one owner; when the owner goes out of scope the value is dropped. This is why there is no garbage collector and why cleanup is predictable.
- **Lifetimes:** you only see `'a` when a function returns a reference tied to an input. Most code never writes one. Prefer returning owned values.
- **`?` operator:** early-return on error, convert the error type automatically.
- **`match`:** like `if/elif` chains over an enum, and the compiler checks you covered every case.
- **Traits and generics:** a generic function says "works for any type that has these methods"; we prefer `dyn Trait` boxes for simplicity.
- **Cargo features:** optional pieces of a crate switched on in `Cargo.toml`, like extras in `pip install pkg[extra]`.
- **Workspace:** one repo containing several crates that build together, like a monorepo of small packages.

## Teaching rules

- Introduce one new concept at a time, right when it is first used.
- Prefer showing the Python line next to the Rust line over prose.
- Never lecture; if the developer wants more, they will ask.
- Keep the explanation in the reply, not in code comments.
