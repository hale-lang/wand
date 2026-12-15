# Friction

What the language or the toolchain made awkward while building wand, with
the working shape. Read before the next task; append when you hit a wall.

## The voice client: `hale api import` and what it cannot type

Voice's caller plane is Open Responses, whose request and response are
`allOf` compositions, so `create_response` imports as `std::json::Value`
in and out. `create_chat_completion` imports typed, but `messages`,
`tools`, `choices` are arrays with no `maxItems`, so they are
`std::json::Value` too: the envelope (usage, model, voice's extension) is
typed, the content is JSON text read with the `std::json` cursors.
Workable: a harness needs its own message shape anyway.

A row that streams is not called through `api::client`, so the stream
goes through `std::http::SseReader` on the same route, with the request
body built by `std::json::Builder`. The credential is handed to the
reader as `bearer:` (a `std::secret::Credential` on a vault slot), so the
key is on the wire and nowhere in the program. Two paths, one key slot.

Node-plane rows reference `./protocol.yaml`, which the import does not
follow (a reference outside the document); they fall back to
`std::json::Value`. Wand does not call them.

## Claims cannot follow `.split(u)` on a Duration (hale 0.41.0)

`let (mins, rest) = d.split(1min);` typechecks and runs, but a claim whose
walk reaches the function is refused: "calls `split` on a receiver the
compiler cannot type, so the walk cannot follow the edge. An unresolvable
edge fails closed". The claims walker does not resolve a unit-dialect
method on a quantity, and the message's remedy (bind the receiver to a
typed local) does not help, since `d` already is one. Workaround: the
quotient form, `d / 1min` for the count and `d - mins * 1min` for the
remainder, which the walker follows. Worth an issue on hale: the dialect's
conversions should be ordinary edges to the claims walk.

## The toolchain under your feet can change

`~/.local/bin/hale` is a shim over `~/.hale/bin`, which a dev build
replaced mid-session (`.hale-pin: dev:…`, reporting 0.33.0); every bounded
list method in the tree stopped resolving at once, which read like a
regression in the last edit. Check `hale --version` first when a whole
seed breaks on a construct that worked a minute ago. Reinstall the latest
release with `curl -fsSL https://hale-lang.org/install.sh | sh`.

## `std::io::fs::mktemp` answers a relative path

`mktemp(prefix, suffix)` creates the file in the process's current
directory and returns `prefix…suffix` with no directory, so a child run with
another `cwd` (the hands run curl in the tree) writes somewhere else than the
parent reads. Give the prefix an absolute directory (`/tmp/wand-fetch-`).
A path that is always absolute would be the kinder contract.

## `run` is a reserved method name on a locus

`fn run(req)` on a locus is refused: `run` is the lifecycle hook. An `api`
row `rpc Ops::run` therefore cannot exist, since the row names the method.
The ops hand is `Ops::exec`. A row-to-method mapping that allowed an alias
would let the wire keep the obvious name.

## `std::process::SpawnOptions` has no stdin

`run_with` cannot feed a child's stdin, and argv is newline-separated and
capped, so a multi-line body (a commit message) goes through a temporary
file (`git commit -F <tmp>`), written and unlinked around the call. A
`stdin: String` option on `SpawnOptions` is the missing piece; the design
already names argv's cap as friction.

## A seed with a `main locus` cannot be imported by its own tests

`hale test ./tui` fails before any test runs: a test's `import ".." as tui`
brings the seed's `main locus App` along, and its claims (`separate_domains`,
`count publishers`) cannot be certified for "instances born outside the
arrangement". The admin receivers in `tui/admin.hl` are therefore exercised
live (a headless pty run) rather than by a unit test. A way to import a
seed's types and free functions without its arrangement, or to scope claims
to the arrangement that declares them, would let the screen seed be tested
like the hands seed is.

## A `ws::Hub` in a main locus without `run()` never listens

A `main locus` whose params hold a `ws::Hub` with streams bound to it, and
whose children do the work, binds nothing: no port opens and nothing is
said. Adding `run() { while !self.draining { std::time::sleep(50ms); } }`
to the main locus makes the hub listen. The compiler's own hub programs all
have such a loop, so the shape is intended, but a hub that never binds
deserves a diagnostic at check time or a line at boot.

## A hub names an imported topic by its merged symbol

A `ws::Hub` stream bound from an imported seed's topic (`core::RowAppended:
self.hub …`) is described, subscribed and delivered as
`__lib_core___record__RowAppended`: the merged-symbol name, with the import
alias and the file stem in it. A client written against the topic's own name
(`RowAppended`, or `core::RowAppended`) is refused, and `hale watch` with
that name says the stream does not exist. The subject (`wand.row`) stays
clean, so a client can map through `GET /.description`, which is what wand's
screen does; the hub should name the stream as the source does.

## A hub is not a route a fleet sees

`hale fleet check` derives routes from `bindings` transports (`unix`,
`shm_ring`, adapters). A `ws::Hub` stream on one binary and the client that
follows it in another are invisible to it: `require subscribes(some screen,
topic core::RowAppended)` fails with "no route in this plan carries it",
although every screen does hear the rows. The counting claims still hold
across the fleet, so wand's fleet states cardinalities and leaves what a
screen hears to the screen's own claims.

## `std::process::signal(child, 0)` terminates the child

A `Child` built by hand (`std::process::Child { pid: p }`) and signalled
with 0, the classic liveness probe, is sent SIGTERM: `sleep` dies with
status 143 the moment it is "probed". A liveness check therefore costs a
spawn (`kill -0` through `std::process::run`), which a screen under
`forbid reaches(screen, effects(spawn))` cannot do; wand's agent lists the
registry with liveness and streams the listing to its screens.

## A linked vocabulary must be heard in full

`hale verify` fails a program for every topic it links and does not
subscribe to ("published but has no subscriber"), publisher or not. A seed
that declares a shared vocabulary (wand's `core`: the rows, notices and
tool reports the loop says and a screen hears) is linked by the legs for
its records and two of its topics; the other six are neither said nor
heard there, and the legs carry their agents' frames tagged instead. The
gate wants a handler for each, so the legs declare six that do nothing. A
way to say "this topic is not this program's" would keep that out of the
source.

## A list's `set` whose value reads the same list through a method (hale 0.45.0)

`self.on.set(i, !self.get(i))`, where `get` reads `self.on`, leaves the
element as it was: the write is lost, with no error. Binding the value
first, `let next = !self.get(i); self.on.set(i, next)`, writes it. The
screen's folded panes hit it (`toggle_fold`); it is filed with the Hale
session with a ten-line repro.

## A copy the verifier names in a loop

`hale verify` flags a value stored into a bounded list inside a loop
when another name still reaches it: an element read with `at(i) or …`,
a `for` element, a parameter. A field taken out by emptying its slot
(and the slot reused by the next field) needs no copy; an entry kept
elsewhere is copied through a literal (`item_copy`, `status_copy`), which
the verifier counts as fresh; a tree is walked with a stack of indexes
rather than by passing a growing list down a recursion.
