# Recipe: a parallel team (two members on one stage)

A copy-pasteable session setup that puts several voices on one stage of a flow, so
the stage settles only when every member has. Grounded in `wand fe83c8f`
(`nightly-2026-12-19-10-gfe83c8f`); the depth is in
[workflows-and-teams.md](../../topics/workflows-and-teams.md) and
[hats-and-queries.md](../../topics/hats-and-queries.md).

## Files here

- [`workflow.txt`](workflow.txt) — one line of the real grammar: three stages, one of
  them with two members side by side.
- [`setup_commands.json`](setup_commands.json) — the `Desk__command` payloads that add
  the participants, set their roles and toolsets, install the flow, set the parallel
  limit, and finally set the goal.

## The grammar, and the trap in it

```
Step @who kind: brief; NextA @{a} work: … | NextB @{b} work: …
```

`;` separates **stages**; `|` separates **members of one stage**. Both are structural:
a `;` or a `|` written inside a step brief silently makes a new stage or a new member.
Keep both out of briefs and out of the text you hand `flow define`.

`@who` is a participant (`@{name}`, added with `meta add`), a hat's name, `@main`, or
`@agent` for a child `wand-agent` started on that step's brief. `kind` is `work`,
`verdict`, or for a plan written on the fly `aggregate`, `route`, `loop`.

## Running it

1. Start a session first (`Desk__new_session`, since a fresh headless `agent.json` starts with `"session": ""`). `Desk__new_session` returns `{"ok": true}` without the id — discover the created session id (e.g. `c1`) via `drive_mcp.py info` or `Admin__sessions`.
2. Replay [`setup_commands.json`](setup_commands.json)`["commands"]` oldest first with the full bearer (`token`), replacing `<conv>` with the session id. Each entry has `{"tool", "args"}` ready for `tools/call` (`Desk__command` with `scope: "/"` for session verbs, `Desk__goal` with `objective` / `stop`). Note: if the agent booted with `--config spawn.json` (`has_settings: true`), define `flows` inside `spawn.json` rather than via `flow define`.
3. Watch progress over `/mcp` with `Admin__plan_show` (`{"conv": "<conv>"}`) and `Admin__team_show` (`{"conv": "<conv>"}`) — MCP wire names use `__` where Hale docs write `::` (`Admin::plan_show` → `Admin__plan_show`).

A typed client is in [`../mcp-driver/drive_mcp.py`](../mcp-driver/drive_mcp.py).

## What the members get, and what they do not

- Each member runs as its own turn, up to the session's `parallel` limit (two by
  default; `parallel 2` sets it explicitly, host config may hold a `parallel_max`).
- A member's toolset is **narrowed, never widened**: `reads` leaves the hands that
  change nothing, `files git` names two families, `meta tools <who> -Ops::exec` is
  everything but the shell, `all` is the session's again. A step's verdict
  (`Work::done`, `Work::fail`) is never narrowed away.
- Parallel members have isolated histories: an in-flight sibling's turn is excluded
  from what a member reads until it settles, so siblings do not read each other's
  half-written work.
- Two members that need the person at once queue their asks oldest first, and every
  answer names the ask it is for.

## Two rules that bite

- **Stop a live goal before replacing it.** `Desk__goal {"conv": "<conv>", "stop": true}`
  first, or the old plan keeps stepping. That is why it heads the command list.
- **A failed member fences its stage.** Running members are cancelled, unstarted ones
  skipped, children included. Re-plan deliberately instead of expecting siblings to
  carry on.

A refused dial, or a 502/503/504 with no wait named, is retried three times (3, 9,
27 s) before the turn fails; a 503/429 carrying `Retry-After` waits for the model
instead, up to half an hour at a time, four times.

## Next

- The other recipes: [headless daemon](../headless-daemon/README.md),
  [MCP driver](../mcp-driver/README.md),
  [workspace sync monitor](../workspace-sync-monitor/README.md).
- Clocks and daemons: [clocks-and-daemons.md](../../topics/clocks-and-daemons.md).
