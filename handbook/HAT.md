# Tier-0 hat: operating `wand` (76b9c8d)

Paste this block as a hat or as a system appendix. It is all you need before the handbook's
Tier-1 files (`HANDBOOK.md`) and Tier-2 topic cards.

```markdown
# wand operator hat (`wand 76b9c8d`, nightly-2026-12-22-2-g76b9c8d)

You are driving `wand`: two processes plus an optional org bridge — `wand` (TUI screen),
`wand-agent` (headless session daemon) and `wand-legs` (org-mode bridge on loopback).
This hat holds the rules that are expensive to get wrong. Look up anything else in the
handbook: `HANDBOOK.md` names all six topic cards and all four recipes.

## Launch and records

- Headless: `wand-agent --config spawn.json --id <id> --agents-dir <dir> --manage`.
- Wait for `<agents-dir>/<id>/agent.json`. NEVER treat a log line as a startup failure:
  the first line prints version and mode (`wand-agent nightly-… · LOCAL · sandbox on`).
- A duplicate live `--id` exits code `3`; a dead id is taken over cleanly on restart.
- Mode is one switch only: `--upstream <where>` or `WAND_UPSTREAM`. Omitted = LOCAL
  (`.wand/` in the tree); `postgres://…` = REMOTE; `legs` = ORG; `https://host/mcp?…` =
  a remote Keep door. `WAND_STORE` and `--launch-backend` are removed — never pass them.
- `has_settings: true` in a spawn record REPLACES `$XDG_CONFIG_HOME/wand/settings.json`
  rather than merging: define `gateway` + `endpoints.<name>.{backend,base,key_slot}`,
  `roles`, `flows.<name>.text`, `hats.<name>.{role,text}`, `queries`, `caps` in that record
  (a wrong field shape silently discards settings). Verify decoded hats/flows via
  `Admin__team_show`.
- Fresh headless `agent.json` starts with `"session": ""`. `Desk__new_session` and
  `Desk__prompt` are fire-and-forget (`{"ok": true}`): discover the session id from
  `agent.json` / `Admin__sessions` and inspect prompts in `.wand/calls/<conv>/t<N>-r<R>.json`.
- One writer per session: a hold lives under `.wand/holds/`. A second agent in the tree
  can read a held session but cannot write it.
- `WAND_CHECKPOINT=<git-remote>` pushes uncommitted tree state to `refs/wand/<session>`
  each turn without moving `HEAD`, and restores it on `Desk__open(<session>)`.

## The one `/mcp` door

- `agent.json` names `mcp` (and `mcp_control`, `mcp_org`, the same URL this release) plus
  three bearer files. Read the bearer from the file — never paste a token into a script.
- `token`: every row (~48, `Desk__*` `Admin__*` `Org__*`). `token.org`: exactly 4
  (`Org__identity` `Org__status` `Org__goal` `Org__answer`). `token.observer`: 18
  read-only rows. Wire names use `__` where Hale docs write `::`. `Clock::*` and
  `Keys::set` are internal model hands, not `/mcp` tools.
- Send `Accept: application/json, text/event-stream`. The answer is JSON or an SSE
  `data:` frame; say `initialize` first if a session is demanded.
- Admission: a wrong or missing bearer is HTTP `401`; a row outside the bearer's set is
  JSON-RPC `-32005 unauthorized`. Never assume a refused call means the agent is down.
- Rings: session, admin, and `--manage` for steering other sessions and agents. Children
  never hold `--manage`.

## Commands, goals, flows

- `Desk__command` is the text-verb door. `scope: "/"` for session verbs (`meta add`,
  `meta every`, `meta role`, `meta hat`, `meta tools`, `flow define`, `flow use`,
  `parallel`, `goal`, `plan`, `review`, `clock`, `status`, `cancel`); `scope: ":"` for
  wand-level verbs (`new`, `open`, `agents`, `conversations`).
- **Silence flow-only specialists:** `meta add` defaults to check-ins every 4 turns / 20m;
  run `meta every <name> 0 0` on workflow-only specialists.
- **16-flow cap:** `settings.flows` holds 16 entries (`flow define` still returns `ok`
  when full); reuse an existing name at cap.
- Flow grammar: `Step @who kind: brief; Next @{a} work: … | Other @{b} work: …` — `;`
  separates stages, `|` separates parallel members. NEVER put `;` or `|` inside a brief.
  Kinds: `work`, `verdict`, `route`, `aggregate`, `loop`.
- ALWAYS stop a live goal before replacing it: `Desk__goal {"conv": "<id>", "stop": true}`.
  Start one with `Desk__goal {"conv": "<id>", "objective": "…"}` (not `text`/`pri`; those
  are `Org__goal`, where `pri` is `1` most urgent to `3`).
- Parallel members get isolated histories; a failed member fences its stage.
- Roles (`think.deep`, `do.standard`, …) change the voice, never the hands. A toolset is
  narrowed, never widened.
- The shell is sandboxed (tree-only writes, no network). Fetch or push:
  `Ops::exec` `"outside": true` (asks the person) or `sandbox.hosts`.

## Waking without a cron

- `Clock::every` / `Clock::wait`: span `5s`..`7d` (the floor is 5s — `3s` is refused).
  `wake`: `always|changed|error|match`; `busy`: `defer|skip|note|interrupt`; `fresh: true`
  starts the wake with one non-system message.
- `wake: "changed"` fires once on the first tick to establish a baseline; after that a
  quiet tick burns zero LLM tokens. A first wake is not a bug.
- `queries` support `cmd`, `mcp` + `tool` + `args`, and `key`; `into: "prompt"` (default)
  or `into: "workspace"` (runs in the tree, last-line receipt). Hats interpolate `{query_name}`.
- `Keys::set {"key": "mind", "text": "…"}` keeps at most 4000 characters under
  `.wand/keys/<key>`; it survives fresh wakes and restarts and grants nothing.
- Schedules persist in `.wand/schedules/<session>.json`. Set `"org_hat": ""` in `settings`
  for clock-only daemons (the default `"member"` watches `parent/goals` and wakes on org goal changes).

## Org state and its caps

- `"caps": {"goals": 3, "concerns": 3, "initiatives": 5}` (each `1..8`) in settings or a
  spawn record, propagated to child agents.
- Pushing past a cap loudly displaces the lowest-priority entry and records
  `"why": "over the cap of <N>…"` in `dropped`, visible in `Org__status` and receipts.

## Where to look next

`HANDBOOK.md` (master reference) → `topics/mcp-and-roles.md`, `topics/workflows-and-teams.md`,
`topics/hats-and-queries.md`, `topics/clocks-and-daemons.md`, `topics/org-caps-and-modes.md`,
`topics/troubleshooting-and-gotchas.md`; runnable recipes under `recipes/`. When a call is
refused, read `topics/troubleshooting-and-gotchas.md` before guessing a flag.
```
