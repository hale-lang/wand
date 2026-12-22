# Recipe: drive a `wand` agent over its `/mcp` door

[`drive_mcp.py`](drive_mcp.py) is a zero-dependency Python 3 client for one running
`wand-agent`: it finds the registry record, reads the bearer from the file named beside
it, speaks Streamable HTTP MCP (plain JSON or SSE `data:` frames), and steers the
session. Python 3.6+ stdlib only — no `pip install`, no SDK.

It targets `wand 76b9c8d` / `nightly-2026-12-22-2-g76b9c8d`.

## What the door is

`wand-agent` serves **one** role-based MCP door on loopback; `mcp`, `mcp_control` and
`mcp_org` in `agent.json` name the same URL, kept so for one release. There is no second
port to open. Admission is per bearer:

| Bearer file | Rows it reaches |
|---|---|
| `token` | every row (~48: `Desk__*`, `Admin__*`, `Org__*`) |
| `token.org` | exactly 4: `Org__identity`, `Org__status`, `Org__goal`, `Org__answer` |
| `token.observer` | 18 read-only rows (`Admin__events`, `kb`, `kb_search`, `kb_topics`, `ledger`, `models`, `plan_show`, `record`, `rules`, `sessions`, `settings_get`, `streams`, `tasks`, `team_show`, `ui_get`, `vault_check`, `Org__identity`, `Org__status`) |

- `tools/list` is filtered per bearer. A call outside the bearer's rows comes back as
  JSON-RPC **`-32005 unauthorized`**; a missing or wrong bearer is refused at the HTTP
  layer with **`401`**.
- Send `Accept: application/json, text/event-stream`; the answer is JSON or an SSE frame.
  A server that wants a session first gets an `initialize` hello from this driver.
- **Wait for `agent.json`**, not for a log line: the first line (`wand-agent
  nightly-… · LOCAL · sandbox on`) is version and mode, not a failure.
- The bearer is read from the file `agent.json` names — never pasted into a script.

## Running it

```sh
# live registered agents (pass --all to include dead/stale records)
drive_mcp.py agents

# one record: operating, upstream, the /mcp URL, which bearer files exist
drive_mcp.py info --record /tmp/wand-agents/watchtower/agent.json

# what a bearer may call
drive_mcp.py tools --record /tmp/wand-agents/watchtower/agent.json --bearer token.org
drive_mcp.py tools --record /tmp/wand-agents/watchtower/agent.json --bearer token.observer

# any row by name
drive_mcp.py call --record /tmp/wand-agents/watchtower/agent.json \
         --tool Admin__events --args '{"conv": "c11", "last": 10}'

# the text-verb door (mutating verbs; for readouts use Admin__sessions / Org__status)
drive_mcp.py command --record /tmp/wand-agents/watchtower/agent.json --conv c1 --scope / --text "parallel 2"
drive_mcp.py command --record /tmp/wand-agents/watchtower/agent.json --scope : --text "new"

# a session goal (Desk__goal); stop the active one before replacing it
drive_mcp.py goal --record /tmp/wand-agents/watchtower/agent.json --conv c1 --stop
drive_mcp.py goal --record /tmp/wand-agents/watchtower/agent.json \
         --conv c1 --objective "keep the tree clean"

# an org goal from above (Org__goal, defaults to token.org; pri 1 most urgent to 3)
drive_mcp.py org-goal --record /tmp/wand-agents/watchtower/agent.json \
         --text "keep the tree clean" --pri 1
drive_mcp.py org-goal --record /tmp/wand-agents/watchtower/agent.json --drop G-1

# replay / follow the conversation record the agent keeps in the tree
drive_mcp.py tail --dir .wand/conversations --lines 20 --follow
```

`--agent <id>` picks a record from the agents directories (`$WAND_AGENTS_DIR`, else
`/opt/hale/agents`, else `~/.local/share/wand/agents`) instead of `--record`. `--url`
points the client at a door directly; `--bearer` takes `token`, `token.org`,
`token.observer`, a bearer file path, or a literal token (for a deliberate bad-bearer
check). `--json` prints machine-readable output.

### Subcommand map

| Subcommand | Row(s) used | What it does |
|---|---|---|
| `agents` | — | list live `agent.json` records under the agents dirs (`--all` includes dead/stale records) |
| `info` | — | print one record; names bearer files, never their contents |
| `tools` | `tools/list` | list the rows a bearer may call |
| `call` | `tools/call` | call any row with a JSON object (`--args` or `--args-file`) |
| `command` | `Desk__command` | `scope: "/"` session mutations (`meta add/role/hat/tools`, `flow define/use`, `parallel`, `clock cancel`, `cancel turn`) or `scope: ":"` wand-level ones (`new`, `open`). Note: view verbs like `status`/`agents` are TUI-only — use `Org__status` / `Admin__sessions` / `drive_mcp.py agents` over MCP. |
| `goal` | `Desk__goal` | set (`--objective "..."`) or `--stop` a session's goal (`--conv` required if fresh `agent.json` has `"session": ""`; call `Desk__new_session` first) |
| `org-goal` | `Org__goal` | push (`--text`, `--pri` `1..3` where `1` is most urgent) or `--drop <id>` a goal from above (defaults to `token.org`) |
| `tail` | — | read/follow `.wand/conversations/*.jsonl` from disk |
| `smoke` | `tools/list` + HTTP | the handbook's gate: `operating == "local"`, `mcp == mcp_control == mcp_org`, `401` on a bad bearer, `tools/list` counts `org == 4`, `observer == 17`, `full >= 40` |

### Exit codes

`0` ok · `1` refused by the door (401, `-32005`, connection) · `2` the tool itself
answered `isError` · `3` no record found or bad arguments.

## Smoke gates it asserts

`drive_mcp.py smoke --record <agent.json>` checks exactly what the handbook's
`verify_handbook.sh` asserts against a live agent. Verified output against a local
`wand-agent`:

```
PASS  operating == local
PASS  mcp == mcp_control == mcp_org
PASS  a bad bearer gets HTTP 401
PASS  tools/list for token.org == 4
PASS  tools/list for token.observer == 17
PASS  tools/list for token >= 40
```

## Troubleshooting

- **`401`** — the bearer file is missing, empty, or the wrong one for the row. Read the
  path from the named file in the record (`token`, `token.org`, `token.observer`); do not
  reuse another agent's token.
- **`-32005 unauthorized`** — the bearer is valid for its own rows only: an observer
  cannot call `Desk__*`, and `token.org` cannot call `Admin__*`.
- **connection refused** — the agent is not running, or the URL came from a stale
  `agent.json` (a restarted agent writes a new port). Re-read the record.
- **no record found** — pass `--agents-dir`; a fresh agent writes its record only after
  it registers.
- **`Desk__command` returns `{"ok": true}`** — many verbs are fire-and-forget; read the
  effect back with `Admin__events`, `Admin__sessions` or `Admin__tasks`.
- **a held session** — a second agent in the tree can read but not write a session held
  under `.wand/holds/`; the writer's receipt says so.

Related: [`../../topics/mcp-and-roles.md`](../../topics/mcp-and-roles.md),
[`../../topics/troubleshooting-and-gotchas.md`](../../topics/troubleshooting-and-gotchas.md),
[`../headless-daemon/README.md`](../headless-daemon/README.md),
[`../workspace-sync-monitor/README.md`](../workspace-sync-monitor/README.md).
