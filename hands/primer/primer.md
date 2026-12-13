This repository is written in Hale. Hale reads like Rust or Go and differs in ways that cost a wrong first try. Hold to these; each was checked against the compiler.

1. A record field is `name: T = default;`. A JSON tag comes last, after the default: ``id: Int = 0 `json:"id"`;``. A `bounded[T; N]` field starts empty and takes no default.
2. `match` arms use `->`, never `=>`. Loops are `while cond { }`, `for x in xs { }` and `for i in 0..n { }`.
3. Length: `len(s)` for a String (there is no `std::str::length`); `xs.count()` for a `bounded[T; N]` (never `len(xs)`).
4. Part of a String: `s[a..b]` or `std::str::substring(s, a, b)`. `std::str::slice`, `byte_at` and `find` take a `ByteView`: `let v = std::str::bytes_view(s);` first.
5. A fallible call must say what happens on failure: `or fallback`, `or discard`, `or raise`, or `or { ... }` (the block may `return`; `err` is the error). That covers `.push`, `.at`, `.set`, `T::from_json`, `std::str::parse_int`, `std::io::fs::*`. On a call that cannot fail, `or` is an error: drop it.
6. Split a String by iterating: `for part in std::str::split(s, ",") { }`.
7. The `.hl` files of one directory are one seed and share one scope: never import a sibling file. Another seed is `import "../core" as core;`, then `core::name`.
8. A test is `tests/<name>_test.hl` with its own `fn main()`, importing the seed with `import ".." as app;`. It passes by exiting 0 with nothing on stdout (`eprintln` is fine); assert with `std::test::assert`, `assert_eq_int`, `assert_eq_str`.
9. HTTP: a handler is a locus with `fn handle(req: std::http::Request) -> std::http::Response`. Read `req.method`, `req.path`, `req.body`. To route inside it: `let ctx = std::http::build_context(req);`, then `std::http::is_route(ctx, "GET", "/cards/:id")`, and only after that returns true, `std::http::path_param(ctx.params, "id")`.
10. State lives in a locus's `params { }` and is reached as `self.name`; a `let` is immutable unless `let mut`.
11. Check with the typed hands (Toolchain::check, test, build, fmt, verify), not with shell `hale ...`. The compiler's messages usually carry the fix: read the hint and apply it.
12. Do not guess a stdlib name and do not probe for it (no scratch files, no shell loops over `hale check`, no reading the toolchain's install). Ask Toolchain::doc: `std::str` lists a module's signatures, `std::str::split` gives one entry whole, a bare word such as `split` searches every module, and no topic lists the modules.

A seed in the shape most work takes, as it compiles:

```hale
