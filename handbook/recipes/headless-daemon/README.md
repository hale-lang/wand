# Recipe: headless daemon from one `spawn.json`

A `wand-agent` that runs all day with nobody at a screen: it wears a hat, reads its own
queries, keeps notes to its later self in a key, and arms its own clock.

Files here: [`spawn.json`](spawn.json) (`has_settings: true`, one record that carries the
settings, the hats, the queries and the caps).

## Run it

```sh
# from the tree the agent should work in
wand-agent --config recipes/headless-daemon/spawn.json \
           --id watchtower --agents-dir /tmp/wand-agents --manage

# then another shell, or a supervisor:
#   wait for <agents-dir>/watchtower/agent.json — never for a log line
```

- `--id <id>` is **one agent's id at a time**: a second live start on the same id exits
  **code 3**; the id of an agent that is gone is taken over cleanly on restart.
- `--agents-dir` (or `WAND_AGENTS_DIR`, else `/opt/hale/agents` when it exists, else
  `~/.local/share/wand/agents`) is where the registry record and the bearers land.
- `--manage` is the third ring of authority: steering sessions and agents other than its
  own. Children and legs' agents never hold it.
- Mode is the one switch, `--upstream <where>` or `WAND_UPSTREAM`; omitted means `LOCAL`
  (a `.wand/` in the tree). `WAND_STORE` and `--launch-backend` are gone — do not pass
  them.
- **Wait for `agent.json`**, not for the first log line: that line is version and mode
  (`wand-agent nightly-… · LOCAL · sandbox on`) and is not a failure.

## What the record carries

With `has_settings: true`, `core/spawn.hl`'s `load_layers()` replaces the user's settings
file with the record's settings, so **anything you want must live in `spawn.json`**:
`flows`, `hats`, `queries`, `caps`. Nothing is inherited from
`$XDG_CONFIG_HOME/wand/settings.json`.

This record sets up:

| Field | What it does |
|---|---|
| `approve` | `"all"` for headless execution (same effect as CLI `--approve all`, within your `--allow` rail). It does not answer a change of scope: a command that asks to leave the sandbox (`"outside": true`) has nobody to ask and does not run, so a daemon that must fetch sets `"sandbox": {"hosts": "…"}`. |
| `org_hat` | `""` disables the default `"member"` hat so pushing or displacing `Org__goal`s never burns extra LLM turns on a clock-only daemon. |
| `roles` | maps logical roles (`do.standard`, `think.quick`, …) to `<model>@<endpoint>`; required for live LLM turns under `has_settings: true`. |
| `caps` | `goals: 3, concerns: 3, initiatives: 5` (each `1..8`), propagated to child agents. Pushing past a cap loudly displaces the lowest-priority item and records `"why": "over the cap of <N>..."` in `dropped`. |
| `endpoints` + `gateway` | `"gateway": "local"` paired with `"endpoints": {"local": {"backend": "openai", "base": "...", "key_slot": ""}}` (never a `"gateways"` map). |
| `flows` | one named flow, `watchtower: {"text": "..."}`, with `;` between stages. Never put `;` or `\|` inside a step brief. |
| `hats` | one hat, `watchtower: {"role": "do.standard", "text": "..."}` (key is `text`, not `body`), interpolating `{mind}` and `{fresh_heads}`. |
| `queries` | `fresh_heads` and `tree_state` (`cmd`, `into: "prompt"`, `refresh: "every_turn"`, `timeout: "30s"`) and `mind` (`{"key": "mind", "refresh": "every_turn"}`). |

## Keys: words to the later self

`Keys::set {"key": "mind", "text": "..."}` writes `.wand/keys/mind` (at most 4000
characters, written whole; writing nothing clears it). Keys outlast a compaction, a fresh
wake and an agent restart, are shared by every thread in the tree that holds `Keys::set`,
and grant nothing — the hands and the scope stay the settings'. A `{mind}` query reads it
back.

## Clocks: the wake

`Clock::every`, `Clock::wait`, `Clock::list`, `Clock::cancel`, and `Keys::set` are **internal model hands** — they are NOT `/mcp` tools (full `tools/list` exposes `Desk__*`, `Admin__*`, and `Org__*` only). To arm a clock from outside, prompt the agent via `Desk__prompt` (passing `"conv": ""` on a fresh headless daemon opens `c1` wearing `launch.hat` automatically):

```sh
drive_mcp.py call --record /tmp/wand-agents/watchtower/agent.json \
  --tool Desk__prompt \
  --args '{"conv":"","text":"Call Clock::every with name=\"watch\", every=\"15m\", wake=\"changed\", fresh=true, query=\"tree_state\", note=\"tree changed; compare with {mind}\"."}'
```

Inspect armed clocks from outside with `Admin__tasks` (works even with `token.observer`), or cancel one via `Desk__command` (`{"conv": "c1", "scope": "/", "text": "clock cancel watch"}`). Note that `Desk__prompt` returns `{"ok": true}` asynchronously — poll `Admin__sessions`, `Admin__events`, or `Admin__tasks`, and inspect exact rendered prompts in `.wand/calls/<conv>/t<N>-r<R>.json`. Verify decoded hats/flows with `Admin__team_show` (not `Admin__settings_get`, which reads the on-disk settings file).

- Span is **`5s` to `7d`**; `3s` is refused with "a clock waits between 5s and 7d".
- `wake`: `always` | `changed` | `error` | `match` (with `contains`). `wake: "changed"`
  fires **once on the first tick to establish a baseline**, then costs zero LLM tokens
  until the output differs.
- `busy`: `defer` (default) | `skip` | `note` | `interrupt`; only the person may set
  `interrupt`.
- `fresh: true` starts the wake with one non-system message (the note and the check).
- A quiet check spends no tokens; a failing one backs off (doubling, up to eight times the
  span or an hour). Clocks persist in `.wand/schedules/<session>.json`, so a restarted
  agent picks them up — and takes the sessions with armed clocks that nobody holds, so a
  clock never fires from two agents.

## Driving it from outside

Nothing needs the agent's files or code: `agent.json` names the `/mcp` URL and the three
bearer files (`token`, `token.org`, `token.observer`); a client reads the bearer from the
file rather than pasting it. Use
[`../mcp-driver/drive_mcp.py`](../mcp-driver/drive_mcp.py). For a read-only or org-facing
daemon, see [`../workspace-sync-monitor/README.md`](../workspace-sync-monitor/README.md).

## Checklist

- `python3 -m json.tool recipes/headless-daemon/spawn.json` before starting.
- Stop an active goal with `Desk__goal {"conv": "<id>", "stop": true}` before replacing it.
- Kill the agent (not `kill -9` a held session blindly): a stale hold under `.wand/holds/`
  still lets a second agent read but not write that session.
