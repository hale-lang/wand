# Troubleshooting and gotchas (`wand fe83c8f`)

The failures an operator or an outside agent actually hits, and the facts that save a
wrong guess. Grounded in `../README.md` and `core/` for `wand fe83c8f` /
`nightly-2026-12-19-10-gfe83c8f`.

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
mode (`wand-agent nightly-… · LOCAL`). A harness should wait for `agent.json` in the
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

**False alarm with `Admin__settings_get`:** on a `has_settings: true` agent running under
an isolated `XDG_CONFIG_HOME`, `Admin__settings_get` reads the on-disk `settings.json`
and returns `"(no settings file yet: every value is its default)"` even when `spawn.json`
decoded cleanly. Verify loaded hats and flows with `Admin__team_show` instead.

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

## MCP: the door, the bearer, the response

- `agent.json` has `mcp`, `mcp_control` and `mcp_org` pointing at the **same URL**: one
  door, no second port. Wait for `agent.json` before dialing.
- Bearer rows are per file: `token` (~45 rows), `token.org` (exactly 4 rows), and
  `token.observer` (17 read-only rows). `tools/list` is filtered per bearer; an
  out-of-scope call returns JSON-RPC `-32005 unauthorized`, and a missing or wrong
  bearer returns HTTP `401`. A supervisor that lists four tools and not forty-five is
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
