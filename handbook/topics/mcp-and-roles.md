# MCP door and roles (`wand 76b9c8d`)

How an outside agent — or another harness, or a supervisor — reaches a running `wand`
agent, and which rows a bearer may reach. Grounded in `../README.md` ("The same rows
over MCP, at one door", "Wand as a member of any organization", "Three rings of
authority") for `wand 76b9c8d` / `nightly-2026-12-22-2-g76b9c8d`.

## Surfaces, in one breath

`wand` is two processes plus an optional org bridge:

| Binary | Role | Listens |
|---|---|---|
| `wand-agent` | one headless session: loop, threads, hands, record, hub | loopback hub + one `/mcp` door |
| `wand` | TUI screen; spawns or attaches to an agent | none (a client) |
| `wand-legs` | host bridge to an organization; starts agents for claims | loopback, beside `<agents>/.legs/` |

`wand-agent` serves **one** role-based MCP door. `mcp`, `mcp_control` and `mcp_org` in its
registry record all name the **same URL**, kept that way for one release. There is no
second port to open.

## The registry record (`agent.json`)

An agent registers one directory per agent under `$WAND_AGENTS_DIR` (else
`/opt/hale/agents` when it exists, else `~/.local/share/wand/agents`), with:

- `agent.json` — pid, hub address, session, title, state, `operating` and `upstream`,
  `sandbox` (`on`, `off`, or `unavailable: <why>`), `egress` and `egress_sock` (the
  agent's proxy for confined commands), the `mcp` URL and `mcp_control` / `mcp_org` (same
  address), and three bearer file names.
- `token` — the agent's own bearer. **All rows** (~48: `Desk__*`, `Admin__*`, `Org__*`).
- `token.org` — the bearer for what is above the agent: **exactly 4 rows**
  (`Org__identity`, `Org__status`, `Org__goal`, `Org__answer`).
- `token.observer` — a read-only bearer: **18 rows** (`Admin__events`, `kb`, `kb_search`,
  `kb_topics`, `ledger`, `models`, `plan_show`, `record`, `rules`, `sessions`,
  `settings_get`, `streams`, `tasks`, `team_show`, `ui_get`, `vault_check`,
  `Org__identity`, `Org__status`).
- when spawned by a launcher/screen, an agent log may sit beside them (foreground `wand-agent` writes logs to stderr).

**Wait for `agent.json`**, never for a log line: the first log line is version and mode
(`wand-agent nightly-… · LOCAL · sandbox on`) and a harness that reads stderr as failure will lie to
itself. Read the bearer from the file named beside the record rather than pasting it
anywhere.

## Admission, per bearer

- `tools/list` is filtered per bearer: a caller sees a tool per row it may call, with that
  row's schema. A supervisor's `token.org` sees 4 tools, not 45. An observer sees 17.
- `tools/call` goes through the same admission as the screen's hub: a call outside the
  bearer's rows comes back as JSON-RPC `-32005 unauthorized`.
- A missing or wrong bearer is refused at the HTTP layer with `401`.
- The door is Streamable HTTP MCP on loopback. Send and accept
  `Accept: application/json, text/event-stream`; the answer may be plain JSON or an SSE
  frame (`data: {...}`). A server that wants a session first is handed one — wand's own
  client says hello first when it is refused without one. Servers that speak MCP over
  stdio are **not** reached.

Smoke-check counts, which is exactly what the repository's `verify_handbook.sh` asserts:
`org == 4`, `observer == 17`, `full >= 40`; a bad bearer gives `401`; `operating == "local"`
and `mcp == mcp_control == mcp_org` in the record.

## Rows worth knowing by name

- **`Desk__*`** — the session's own rows, the ones every screen uses. `Desk__command` is
  the text-verb door: `scope: "/"` for session commands (`meta add`, `meta role`,
  `meta hat`, `meta tools`, `flow define`, `flow use`, `parallel`, `goal`, `plan`,
  `review`, `clock`, `status`, `cancel`) and `scope: ":"` for wand-level ones (`new`,
  `open`, `agents`, `conversations`). Typed verbs exist too (`Desk__prompt`,
  `Desk__answer`, `Desk__cancel`, `Desk__new_session`, `Desk__open`, `Desk__goal`,
  `Desk__wear`, `Desk__quit_agent`, `Desk__settings_put`); `Desk__open(<session>)` in a
  clean differing tree restores a checkpointed tree when the record exists. Note that
  `Desk__new_session` and `Desk__prompt` are fire-and-forget and return only `{"ok": true}`
  — read the created session id from `agent.json` / `Admin__sessions`, and poll
  `Admin__sessions`, `Admin__events` or `Admin__tasks` for completion.
- **`Admin__*`** — the harness's record and configuration: `sessions`, `events`,
  `record` (rows from a byte cursor, `next` to read on), `streams` (each stream's subject,
  payload type and example), `settings_get` (the settings the agent runs by, as they are
  kept: its spawn record's on a `has_settings: true` agent, else `settings.json`; a row
  that changes a setting writes the same place), `settings_put`, `rules` (the rules in
  effect for the hands: id, whose, verdict, hand, pattern, reason), `rule_set` and
  `rule_drop` (a rule of the person's by id; both ask the person), `models`, `vault_check` (requires `{"slot": "<name>"}`
  — existence only, never contents; `{}` returns `-32602`), `plan_show`, `plan_amend`,
  `goal`, `ledger`, `tasks` (every clock and watch in the tree), `ui_get` / `layout_set` /
  `theme_define`, `kb`, `kb_topics`, `kb_search`, `hat_refresh`, `team_show`,
  `propose_team`, `propose_plan`, `propose_flow`.
- **`Org__*`** — the membership contract: `identity` (id, host, tree, parent, position,
  charter, members), `status` (records the caller may see), `goal` (`text`, `pri`, or
  `drop`), `answer` (`id` of the record, `words`).

A client that drives an agent needs nothing but these surfaces: `Admin__record` replays
history, `Admin__streams` follows events, `Desk__*` steers the session. It never has to
read the agent's files or code.

## Rings and refusals

Three rings of authority bound what a caller may do:

1. **Session** — its own tree, record, participants and hats. Every agent has this.
2. **Admin** — the harness's configuration, this session's plan and goal, any session's
   record. A person's screen has it; children and legs' agents start with `--no-admin`.
3. **Manage** — steering *other* sessions and *other* agents: `Admin__goal` and
   `Admin__plan_amend` on another session, and every `Admin` and `Desk` row plus the
   writes of the `Org` surface of another agent. Only an agent started with `--manage`
   has it; children never do.

Out-of-ring calls return a refusal receipt and land in the ledger like any other call. A
change of scope asks the person whatever the approve mode: a settings write, a loosened
hand, a new read root, a rewritten hat, a new gateway or MCP server, a change to the
sandbox (`sandbox`, `sandbox_net`, `sandbox_reads`, `sandbox_hosts`), a rule set or
dropped, and an `Ops::exec` that asks to leave the sandbox (`"outside": true`).

## MCP as a client (wand calling out)

`mcp` in the settings names other MCP servers (`name`, URL, token file each). Their tools
are offered to the main thread as hands `<server>__<tool>`, listed in the toolset pane,
under the ask policy by default, and answered as receipts the guard reads. Another wand
agent's admin server is just such a server, so one session can read or steer another.
A hat section may read from one too (`mcp:notes/notes://team/rules`).

## Role bindings

Roles (`think.quick`, `think.deep`, `do.standard`, `decision`, …) are bound per catalog in
`~/.config/wand/settings.json`, and a row written `model@name` sends that role to the
gateway called `name`. `--config <file>` (a spawn record with the same field names) sits
over the settings file, and individual flags over both. A role that speaks through a `cli`
gateway works through that harness's own hands, so wand offers it no tools.

## Next

- Runnable client: [`../recipes/mcp-driver/drive_mcp.py`](../recipes/mcp-driver/drive_mcp.py)
  with [`../recipes/mcp-driver/README.md`](../recipes/mcp-driver/README.md).
- Modes and upstreams (one switch, `--upstream <where>` or `WAND_UPSTREAM`, and no other):
  [`org-caps-and-modes.md`](org-caps-and-modes.md).
- Failure signatures: [`troubleshooting-and-gotchas.md`](troubleshooting-and-gotchas.md).
