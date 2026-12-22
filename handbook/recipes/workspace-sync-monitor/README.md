# Recipe: workspace sync monitor (drift between a tree and its docs)

A `wand-agent` that wakes itself on a clock, checks whether the tree and the docs that
describe it still agree, and costs nothing while they do — it keeps its notes to its
later self in a key and only spends a turn when the check output changes.

Files here: [`spawn.json`](spawn.json) (`has_settings: true`, carrying the hat, the
queries, the flow, the gateway and the caps). It is the periodic counterpart of
[the headless daemon recipe](../headless-daemon/README.md).

## Run it

```sh
# from the tree to be monitored
wand-agent --config recipes/workspace-sync-monitor/spawn.json \
           --id drift --agents-dir /tmp/wand-agents --manage

# wait for <agents-dir>/drift/agent.json — never for a log line
```

Then prompt the agent over `/mcp` (`Desk__prompt` with `"conv": ""` opens `c1` wearing `launch.hat: "drift"`) to arm its standing clock via its internal `Clock::every` hand:

```sh
drive_mcp.py call --record /tmp/wand-agents/drift/agent.json \
  --tool Desk__prompt \
  --args '{"conv":"","text":"Call Clock::every with name=\"drift\", every=\"30m\", wake=\"changed\", fresh=true, busy=\"defer\", query=\"drift_check\", note=\"the tree and the docs drifted apart; compare with {mind} and act, else answer in one line\"."}'
```

Note: `Clock::every`, `Clock::list`, `Clock::cancel`, and `Keys::set` are **internal model hands**, not `/mcp` tools. From outside over `/mcp`, inspect clocks with `Admin__tasks` (even via `token.observer`) and cancel one with `Desk__command` (`{"conv": "c1", "scope": "/", "text": "clock cancel drift"}`). The hat asks for the same clock name on every wake, so re-arming replaces it rather than stacking a second one.

## The queries this record defines

| Query | Kind | What it does |
|---|---|---|
| `sync_tree` | `cmd`, `into: "workspace"`, `timeout: "2m"` | `git fetch --all` and a heads report; the command runs in the workspace root for what it leaves in the tree, and `{sync_tree}` becomes only the receipt, the last line it printed. |
| `docs_state` | `mcp` + `tool` + `args`, `into: "prompt"`, `max_chars: 2000` | reaches the docs MCP server named in the settings (`mcp.docs`), cut at 2000 characters. |
| `drift_check` | `cmd`, `into: "prompt"` | the quiet **check** the clock runs first: a short heads and dirty-count line plus the diff stat under `docs/`. Its output is what `wake: "changed"` compares against last time. |
| `mind` | `key`, `refresh: "every_turn"` | reads `.wand/keys/mind`, the monitor's own notes to its later self. |

With `has_settings: true`, `core/spawn.hl`'s `load_layers()` replaces the user's
settings file with this record's, so everything the hat names lives in `spawn.json`.
Replace `mcp.docs.url` and its `token_file` with your own server; it is a plain
loopback URL and a file path, no secret in the file.

## Why it is quiet

- `Clock::every` accepts a span from **`5s` to `7d`** (`3s` is refused). A standing
  clock counts from the end of each wake's turn, so fires never pile up.
- A **check** (`query`, `run`, or `tool` + `args`) runs first and spends no LLM tokens.
  A failing check backs off (doubling, up to eight times the span or an hour).
- `wake: "changed"` **fires once on the first tick to establish a baseline**, then burns
  zero tokens until the output differs. The first wake is expected, not a bug.
- `fresh: true` wakes into a fresh history: the note and the check, not the
  conversation so far. `busy: "defer"` holds a fire until the turn ends and folds later
  ones into it. Only the person may set `interrupt`.
- Clocks persist in `.wand/schedules/<session>.json`, so a restarted agent picks them
  up — and takes sessions with armed clocks that nobody holds, so a clock never fires
  from two agents at once.

## What it writes back

`Keys::set {"key": "mind", "text": "..."}` writes `.wand/keys/mind` (at most 4000
characters, written whole; writing nothing clears it). The key outlasts a compaction, a
fresh wake and an agent restart, is shared by every thread in the tree that holds
`Keys::set`, and grants nothing: the hands and the scope stay the settings'. A key of
this kind is also a check of its own — a clock whose check is a key query wakes when the
key changes.

## Checklist

- `python3 -m json.tool recipes/workspace-sync-monitor/spawn.json` before starting.
- Point `mcp.docs` at a server that answers; a source that fails leaves its section out
  of the prompt and says why in the events, once.
- A freshly booted headless `agent.json` starts with `"session": ""`; call `Desk__new_session` (or `Desk__prompt` with `"conv": ""`) before session-scoped calls. `"approve": "all"` is already set in `spawn.json` for unattended runs.
- Stop an active goal with `Desk__goal {"conv": "<id>", "stop": true}` before replacing it.

## Next

- Keys, queries and hat sections in depth: [hats-and-queries.md](../../topics/hats-and-queries.md).
- Clocks, spans and checks: [clocks-and-daemons.md](../../topics/clocks-and-daemons.md).
- Driving the agent: [drive_mcp.py](../mcp-driver/drive_mcp.py).
