# Troubleshooting and gotchas (`wand 76b9c8d`)

The failures an operator or an outside agent actually hits, and the facts that save a
wrong guess. Grounded in `../README.md` and `core/` for `wand 76b9c8d` /
`nightly-2026-12-22-2-g76b9c8d`.

## Removed switches — do not recommend them

`WAND_STORE` and `--launch-backend` are **gone**. Anything that still sets them is a
stale note. The one switch is `--upstream <where>` (or `WAND_UPSTREAM`); with no word
the mode is LOCAL and nothing is inferred.

## Start-up refusals and exit codes

| Symptom | Cause and what to do |
|---|---|
| exit **3**, "this id is held" | another live `wand-agent --id <id>` owns the id. Only one agent to an id: a second live start is refused, never a takeover; a dead id is cleanly taken over on restart. Use another `--id`, or stop the old agent (`:stop <id>`). |
| exit **3**, host limit | `/etc/wand/host.json` (`WAND_HOST_CONFIG`) caps `max_agents` live at once; `:agents` lists them, `:stop` ends one. |
| exit **2**, "no wand-legs on this machine serves agents an upstream" | `--upstream legs` with no `wand-legs` registered beside the agents (`<agents>/.legs/`). Start the legs, or drop `--upstream`. |
| exit **2**, store not ready | the upstream did not answer. An upstream that does not answer is a refusal to start, never a fall back to another mode. |
| the gateway key is refused | a vault slot that ends in a newline is refused with a message saying so. Write the raw key with no trailing newline to `~/.cache/hale/vault/<slot>` (or under `$HALE_VAULT_DIR`), mode 600. |
| `expected top-level declaration, got Ident("role")` | an older `hale` is first on `PATH`; put `$HOME/.hale/bin` before any other. |
| SIGILL on another machine | the build was tuned to the CPU it was built on; take the released portable build (or `--target-cpu portable`). |

**Do not read a log line as failure.** The agent's first line names its version and
mode (`wand-agent nightly-… · LOCAL · sandbox on`). A harness should wait for `agent.json` in the
agents directory and read the bearer from the file named beside it, not parse stderr or
stdout.

## The `spawn.json` trap: settings are not merged

`core/spawn.hl`'s `load_layers()`: when the record carries `has_settings: true`, the
record's `settings` **replace** the user's `$XDG_CONFIG_HOME/wand/settings.json`
(`~/.config/wand/settings.json`), not merge over it. Define **`flows`, `hats`,
`queries`, `caps`, `endpoints`/`gateway` and roles in `spawn.json` itself**. A spawn
record with a settings object and no `queries` means a hat that names `{alerts}` gets
nothing. Conversely, a record that carries only `launch` leaves the person's settings
live (that is what a screen's record does), so `has_settings` is the switch that
decides which world you are in. A child agent's record always sets it true (the
parent's settings are the child's), so a child inherits the parent's world verbatim.

**Where a changed setting goes.** On a `has_settings: true` agent, `Admin__settings_get`
gives the record's settings, and a row that changes one (`settings_set`, `rule_set`,
`policy_set`, …) writes the spawn record, never the person's `settings.json`; the session
takes it at once. `Admin__team_show` still shows decoded hats and flows. (Before
`b53726c` those rows read and wrote `settings.json`, which such an agent does not read.)

## Clocks that never fire (or fire too often)

- **span too short**: the floor is `5s` (`CLOCK_MIN_S`); `3s` is refused with "a clock
  waits between 5s and 7d" (`CLOCK_MAX_S = 604800`). Use `5s` or more, up to `7d`.
- **`wake: "changed"` fires once at baseline.** A monitor built on it wakes the thread
  on the first tick, then burns zero LLM tokens until the check output changes. Do not
  mistake that first wake for a bug.
- **`busy: "interrupt"` refused from a thread.** Only the person may set it
  (`/clock interrupt <name> on`); a thread asking for it is refused. Use `note` (said
  into the running turn) or `defer` (default, delivered after the turn).
- **clocks live per session** in `.wand/schedules/<session>.json` (migrated from the
  older `.wand/clocks.json`). If a restored agent is not firing a clock, check the
  session's file; an agent at start takes sessions with armed clocks that nobody holds,
  so a clock never fires from two agents at once.
- **a `run` check needs `Ops::exec`.** The shell check is ruled on once by the ops
  position when the clock is set, and is held only by a thread that holds `Ops::exec`;
  a child started with `--no-admin` or a narrow `--allow` may not hold it. Prefer
  `tool` or a named `query` there.
- **a `run` check or a watch that needs the network gets none.** Both run behind the
  sandbox (below). A named `query` is the person's own and runs unconfined: use one for a
  check that reaches a host.
- A failing check backs off (doubling, up to eight times the span or an hour) — a
  failing check is quiet, not silent forever.
- **Unexpected wakes when pushing `Org__goal`s:** by default `org_hat` is `"member"`,
  which watches `parent/goals` and wakes the thread whenever org goals are added or
  displaced. Set `"org_hat": ""` in `settings` for clock-only daemons so org state changes
  never burn extra LLM turns.
- **Auditing prompts and `fresh: true`:** exact model requests live in
  `.wand/calls/<conv>/t<N>-r<R>.json` (not in `.wand/conversations/`).

## The `--config` + `--manage` headless launch

- `--manage` is the third ring: steering sessions/agents other than your own
  (`Admin__goal`, `Admin__plan_amend`, another agent's Admin/Control rows and its `Org`
  writes). Children and legs' agents never hold it. A call outside your ring comes back
  as a refusal receipt and goes in the ledger; it is not a crash.
- `--agents-dir` (else `WAND_AGENTS_DIR`, else `/opt/hale/agents` when writable, else
  `~/.local/share/wand/agents`) is where the record lands. Point every test at a
  throwaway directory in `/tmp` so a smoke run leaves nothing behind.
- Settings changes that alter scope always ask the person whatever the approve mode
  (`approve` `ask` / `auto` / `all`): read roots, a loosened hand, a rewritten hat, an
  added gateway or MCP server. A headless agent should set `"approve": "all"` in
  `spawn.json` (or `--approve all` on the CLI) with a deliberate `--allow` rail.

## The sandbox: a command that fails where it used to work

What a thread has the hands run (`Ops::exec`, `Ops::watch` and its later runs, a clock's
`run` check, `Toolchain::*`, the git hands) is confined by the kernel, **on by default**:
`sandbox-exec` on macOS, `bwrap` on Linux.

- It writes the working tree, the temp directory and the caches, and **never the tree's
  `.wand/`**; it cannot read the vault, the agents registry (any of them), `~/.ssh`,
  `~/.aws`, `~/.gnupg`, `~/.netrc`, `~/.config/gh` and the like; it reaches no host but
  loopback.
- **`Operation not permitted`, `Read-only file system`, `Could not resolve host`** from a
  command are the wall. Its output ends with a note saying so.
- **A fetch, a push, an install:** call `Ops::exec` again with `"outside": true`. That
  asks the person every time, whatever the approve mode, and runs with no wall if they
  say yes. With nobody to ask it does not run: a headless daemon that must fetch lists
  hosts instead.
- **Or list hosts:** `"sandbox": {"hosts": "github.com, static.crates.io"}`. A confined
  command is then given `HTTPS_PROXY` at the agent's own proxy (`agent.json` `egress`),
  reaches those hosts and no other, may write the package managers' stores, and stays
  confined. An unlisted host gets `403` from the proxy and a note naming the hosts
  allowed. On Linux this needs `wand-relay` beside `wand-agent`.
- **`sandbox unavailable: …`** on the first log line and in `agent.json`: the wall was
  asked for and cannot be made, and every shell hand **refuses** (nothing runs unconfined
  in its place). Ubuntu 24.04 and later need
  `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0` for `bwrap`.
- **Off:** `"sandbox": {"on": "off"}` in settings or the spawn record is the old
  behaviour; `"net": "on"` leaves the network open; `"reads": "granted"` confines reading
  to the tree and `read_roots`. Each is a change of scope.
- **Not confined:** what is the person's own: a hat's `cmd:` source they allowed, a
  `query` in the settings, the checkpoint.

## Rules: a command refused or run before any judge

Rules (a hand, a regex, `allow` / `ask` / `deny`) answer for a call before a model is
asked. `Admin__rules` lists what is in effect and whose each is.

- **Refused outright by a shipped rule:** `sudo …`, a shell fed from a pipe
  (`curl … | sh`), `rm -rf` of the home or the root, `dd` to a device, `mkfs`. The receipt
  says `refused by a rule (<id>)`.
- **Ask:** `git reset --hard`, `git clean`, a branch changed, `ssh`, `docker`, `kubectl`,
  and a reading command told to write or act (`find -delete` / `-exec`, `sort -o`,
  `--output`, `rg --pre`).
- **Run with no judge asked** (behind the sandbox only): git reads, the tree's toolchain
  (`hale`, `cargo`, `go`, `npm`/`pnpm`/`yarn` scripts, `pytest`, `make`), commands that
  read and print. Under `approve: ask` the person is still asked, as for any `Ops::exec`.
- A line is read as its commands: `cargo test; curl x | sh` is not allowed by the rule
  for `cargo`, and a line that writes a file with `>` or holds a backquote is never
  allowed by a rule.
- **Yours:** `"rules": {"<id>": {"pattern": "…", "verdict": "ask", "reason": "…"}}` in
  settings, or `Admin__rule_set` / `Admin__rule_drop` (both ask the person). Yours are
  read first. A pattern is the whole command; `^` and `$` around it are taken off.
- The ops position may add rules of its own as it rules (kept in the tree's
  `.wand/rules.jsonl`, listed as `ops`, an event labelled `rule` when one is added or
  left out).

## MCP: the door, the bearer, the response

- `agent.json` has `mcp`, `mcp_control` and `mcp_org` pointing at the **same URL**: one
  door, no second port. Wait for `agent.json` before dialing.
- Bearer rows are per file: `token` (~48 rows), `token.org` (exactly 4 rows), and
  `token.observer` (18 read-only rows). `tools/list` is filtered per bearer; an
  out-of-scope call returns JSON-RPC `-32005 unauthorized`, and a missing or wrong
  bearer returns HTTP `401`. A supervisor that lists four tools and not forty-eight is
  not broken — that is the design.
- Streamable HTTP: send `Accept: application/json, text/event-stream`. The answer may
  be an SSE `data: {...}` line or plain JSON; parse both. A server holding the client
  in a session answers 400 when refused without one — say hello (`initialize`) first.
- `Admin__vault_check` requires `{"slot": "<name>"}` — calling it with `{}` returns
  JSON-RPC `-32602` (`malformed`).
- `Desk__new_session` and `Desk__prompt` return `{"ok": true}` immediately (no session id
  or turn body in the reply); read the session id from `agent.json` / `Admin__sessions`
  and poll `Admin__sessions` / `Admin__events` / `Admin__tasks`.
- A `host` in a bearer or URL that is a private or internal hostname is refused by
  `Web::fetch`'s denylist; use `curl` for loopback checks and keep internal hostnames
  out of tracked files.

## Workflows, goals and teams

- **Never put `;` or `|` inside a step brief.** `;` separates stages and `|` separates
  parallel members; a brief with either splits a step.
- Parallel members have isolated histories (in-flight sibling turns are excluded until
  they settle). A member that fails fences its stage: running siblings are cancelled,
  unstarted ones skipped.
- **Stop an active goal before replacing it**: `Desk__goal {"conv": "<id>", "stop":
  true}`, then start the new one. A goal left running keeps the planner's hand busy.
- **Headless team/flow setup without flashing a TUI proposal:** Under default
  `proposals: "review"`, calling `Admin__propose_team` or `Admin__propose_flow` over MCP
  leaves a pending proposal flashing in the TUI (and `Desk__command` `review` only opens
  the review page; it does not approve/reject headlessly). Prefer `Desk__command`
  (`scope: "/"`) with `meta add`/`meta role`/`meta hat`/`meta tools` and `flow define`/
  `flow use`, which apply immediately and cleanly.
- `Desk__command` scope: `"/"` for session commands (`meta add`, `meta role`, `meta
  hat`, `meta tools`, `flow define`, `flow use`, `parallel`, `goal`, `plan`, `review`,
  `clock`, `status`, `cancel`); `":"` for wand-level ones (`new`, `open`, `agents`,
  `conversations`). A verb sent to the wrong scope is named, not run.
- Hats are files (`~/.config/wand/hats/<name>.md`). A `cmd:`, `url:` or `mcp:` sourced
  section runs only once the person allows it with `/hat allow <name>`; a failing or
  waiting source leaves its section out of the prompt and says why in the events, once.
- `query` + `into: "workspace"` gives only a receipt line in the prompt; the work is what
  it left in the tree. A `key` query must use `into: "prompt"` — the hand returns "query
  <name> reads a key, which goes into the prompt" otherwise.

## Org caps and dropped entries

Going over a cap is loud, never silent: the least urgent entry is pushed out and the
drop is recorded with `"why": "over the cap of <N>"` in `dropped`, visible in
`Org__status` and in the `Status::entry` receipt. Caps are `1..8` each
(`"caps": {"goals": N, "concerns": N, "initiatives": N}`, defaults 3/3/5), and an
agent's children take its caps with its settings. An entry with no `text` is refused
("a new entry needs its text"); a goal must name its child in `to`. A record holds at
most 24 fields — clear one first.

Related: [clocks and daemons](clocks-and-daemons.md), [org caps and modes](org-caps-and-modes.md),
[MCP and roles](mcp-and-roles.md).
