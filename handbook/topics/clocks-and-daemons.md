# Clocks and headless daemons (`wand 76b9c8d`)

A `wand-agent` can watch something all day without a cron around it: it sets its own
clocks, keeps notes to its later self in keys, and wakes on a change. Grounded in
`../README.md` ("The clock", "Queries", "Keys", "Operating modes") and
`../core/clocks.hl`, `core/spawn.hl`, `core/queries.hl`, `core/keys.hl` for
`wand 76b9c8d` / `nightly-2026-12-22-2-g76b9c8d`.

## Starting a headless agent

```sh
wand-agent --config spawn.json --id <id> --agents-dir <dir> --manage
```

- `--id <id>` is one agent's id at a time. A second live start on the same id exits
  **code 3**; the id of an agent that is gone is cleanly taken over. `--agents-dir`
  (or `WAND_AGENTS_DIR`, else `/opt/hale/agents` when it exists, else
  `~/.local/share/wand/agents`) is where the registry record lands.
- `--manage` is the third ring: steering sessions and agents other than your own
  (`Admin__goal`, `Admin__plan_amend`, another agent's Admin/Control rows and its `Org`
  writes). Children and legs' agents never hold it.
- `--config` is a spawn record: `settings` + `launch` (+ `legs` for `wand-legs`).
  With `has_settings: true`, `core/spawn.hl`'s `load_layers()` replaces the user's
  settings file with the record's settings, so define **`gateway`, `endpoints`, `roles`,
  `flows`, `hats`, `queries` and `caps` in `spawn.json`** or they are empty. Set
  `"org_hat": ""` for clock-only daemons: the default `"member"` hat watches
  `parent/goals` and wakes the thread on org goal pushes or cap displacements.
- Configuration is three layers, each over the one below: the settings file,
  `--config <file>`, then individual flags. `--upstream` is the launcher's word and no
  setting names it.
- **Wait for `agent.json`, not for a log line.** The first log line is version and mode
  (`wand-agent nightly-… · LOCAL · sandbox on`); a harness that treats it as a startup failure will
  lie to itself.
- An upstream that does not answer is a refusal to start, never another mode.
  Registration writes `agent.json` (pid, hub, session, `operating`, `upstream`, `mcp`,
  `token_file`, `org_token_file`, `observer_token_file`).

## Clocks: `Clock::wait`, `Clock::every`, `Clock::cancel`, `Clock::list`

- A clock has a name (the same name again replaces it) and a `note` the thread is told
  when it wakes. `Clock::cancel` stops one, `Clock::list` lists them.
- Span: **`5s` to `7d`** (`CLOCK_MIN_S = 5`, `CLOCK_MAX_S = 604800` in
  `core/clocks.hl`; a shorter span is refused with "a clock waits between 5s and 7d",
  so `3s` is not a span).
- A clock counts from the end of the turn that set it (a standing one from the end of
  each wake's turn), so fires never pile up. `fixed` keeps it on the wall clock's grid.
- Persisted per session in `.wand/schedules/<session>.json` (migrated from the older
  tree-wide `.wand/clocks.json`), so a restarted agent picks its clocks up. At start an
  agent takes the sessions with armed clocks that nobody holds, so clocks resume after a
  restart and never fire from two agents.

**Checks before waking.** A clock may carry a check that runs first:

| Field | What it is |
|---|---|
| `run` | a shell command in the tree, ruled on once by the ops position when the clock is set; the thread must hold `Ops::exec`. It runs behind the sandbox: no network beyond loopback, writes only in the tree (use a `query` for a check that reaches a host) |
| `tool` + `args` | an MCP tool the thread is offered (`<server>__<tool>` style) |
| `query` | one of the person's `queries`, by name (including a key query) |

A quiet check spends no LLM tokens; a failing one backs off (doubling, up to eight
times the span or an hour).

**When it wakes.** `wake`: `always` | `changed` | `error` | `match` (with `contains`).
Note that `wake: "changed"` fires **once on the first tick to establish a baseline** —
the monitor then costs nothing until the output differs. `fresh: true` starts the wake
with the thread's history afresh: the note and the check, one non-system message.

**When it is busy.** `busy`: `defer` (default: held and given once the turn ends; later
fires fold into it), `skip` (drop this fire), `note` (said into the running turn before
its next round), `interrupt` (stops the running turn). Only the person may set
`interrupt`; a thread asking for it is refused.

Every fire is recorded with what it did, and main's record keeps a `clocks` field
saying how many are set and which fires next. `Admin__tasks` lists every clock and
watch of the tree over MCP. Per-turn model request payloads (useful for auditing `{query}`
interpolation and `fresh: true` truncation) are saved under
`.wand/calls/<conv>/t<N>-r<R>.json`. From the screen: `/clock`, `/clock cancel <name>`,
`/clock interrupt <name> on`.

## Queries and keys: a thread's own words, read back

A `queries` entry in the settings (or `spawn.json`) is a named, repeatable fetch:

```json
"queries": {
  "alerts": {"mcp": "notes", "tool": "search",
             "args": {"query": "level:error", "window": "5m"}, "refresh": "every_turn"},
  "fresh_main": {"cmd": "git -C repos/svc fetch -q && git -C repos/svc rev-parse --short HEAD",
                 "into": "workspace", "timeout": "2m"},
  "mind": {"key": "mind", "refresh": "every_turn"}
}
```

- `cmd` (multi-line shell in the tree), `mcp` + `tool` + `args` (multi-line JSON), or
  `key`.
- `refresh`: `once` (the default, at the thread's first turn) or `every_turn`. A hat
  names a query as `{name}`.
- `into: "prompt"` (default) makes `{name}` the output, cut at `max_chars` (4000).
  `into: "workspace"` runs in the tree for what it leaves behind, and `{name}`
  becomes only a receipt: the last line it printed.
- `timeout` is a span up to `30m` (`10s` by default).
- A key query reads a key the tree keeps: `Keys::set {"key": "mind", "text": "..."}`
  writes it to `.wand/keys/<key>` (at most 4000 characters, written whole; writing
  nothing clears it). Keys outlast a compaction, a fresh wake and an agent restart, are
  shared by every thread in the tree that holds `Keys::set`, and grant nothing — the
  hands and the scope stay the settings'. A clock whose check is a key query wakes when
  the key changes.

Recipes: [headless daemon](../recipes/headless-daemon/README.md),
[workspace sync monitor](../recipes/workspace-sync-monitor/README.md). Related:
[org caps and modes](org-caps-and-modes.md), [troubleshooting](troubleshooting-and-gotchas.md).
