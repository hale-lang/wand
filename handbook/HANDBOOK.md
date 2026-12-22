# `wand` Agent Handbook — master reference (`v1.0` · `wand 76b9c8d`)

Tier-1 map of everything an outside agent or operator needs to discover, configure, drive
and troubleshoot `wand` (`76b9c8d` / `nightly-2026-12-22-2-g76b9c8d`). Read this once,
then open only the topic card or recipe you need — each one is self-contained and grounded
in `wand`'s own sources.

Start here after the Tier-0 hat ([`HAT.md`](HAT.md)) and the operator entry point
([`README.md`](README.md)).

## The machine in one page

`wand` is **two processes plus an optional org bridge**:

| Binary | Role |
|---|---|
| `wand` | TUI screen; the operator's view of a session |
| `wand-agent` | headless session daemon: serves the MCP door, runs flows, goals and clocks |
| `wand-legs` | org-mode upstream bridge on loopback, for the ORG mode |

Operating mode is **one switch**: `--upstream <where>` or `WAND_UPSTREAM`. Omitted means
`LOCAL` (state under `.wand/` in the tree); `postgres://…` means `REMOTE`; `legs` means
`ORG` (through `wand-legs`); `https://host/mcp?token_file=…` reaches a remote Keep door.
The old store and launch-backend switches are gone — do not pass them.

A running agent writes `<agents-dir>/<id>/agent.json`: its registry record, naming
`operating`, `upstream`, the MCP URL and the three bearer files. **Wait for that file**,
never for a log line — the first line is version and mode, not a failure. A duplicate
live `--id` exits code `3`.

## The progressive path

1. **Tier 0 — always on:** [`HAT.md`](HAT.md), the wrapped hat block (`<= 1500` approx
   tokens). Paste it as a hat or as a system appendix.
2. **Tier 1 — this file:** the map, plus the manifest [`index.json`](index.json) a tool can
   read to resolve every path below.
3. **Tier 2 — one card at a time**, chosen by what you are doing:
   - Reaching an agent, rows, rings: [`topics/mcp-and-roles.md`](topics/mcp-and-roles.md)
   - Plans, flows, parallel members, teams: [`topics/workflows-and-teams.md`](topics/workflows-and-teams.md)
   - Hats, queries, keys: [`topics/hats-and-queries.md`](topics/hats-and-queries.md)
   - Clocks, wakes, headless daemons: [`topics/clocks-and-daemons.md`](topics/clocks-and-daemons.md)
   - Modes, holds, checkpoints, org caps: [`topics/org-caps-and-modes.md`](topics/org-caps-and-modes.md)
   - Refusals, exit codes, wrong guesses: [`topics/troubleshooting-and-gotchas.md`](topics/troubleshooting-and-gotchas.md)
4. **Recipes — runnable, copy-pasteable:**
   - [`recipes/headless-daemon/README.md`](recipes/headless-daemon/README.md) with [`spawn.json`](recipes/headless-daemon/spawn.json)
   - [`recipes/mcp-driver/README.md`](recipes/mcp-driver/README.md) with [`drive_mcp.py`](recipes/mcp-driver/drive_mcp.py)
   - [`recipes/parallel-team/README.md`](recipes/parallel-team/README.md) with [`workflow.txt`](recipes/parallel-team/workflow.txt) and [`setup_commands.json`](recipes/parallel-team/setup_commands.json)
   - [`recipes/workspace-sync-monitor/README.md`](recipes/workspace-sync-monitor/README.md) with [`spawn.json`](recipes/workspace-sync-monitor/spawn.json)

## Fast facts that decide the next step

**Reaching a running agent.** One role-based `/mcp` door: `mcp`, `mcp_control` and
`mcp_org` in `agent.json` name the same URL. Admission is per bearer — `token` reaches
every row (~48), `token.org` exactly 4 (`Org__identity`, `Org__status`, `Org__goal`,
`Org__answer`), `token.observer` 18 read-only rows. A wrong or missing bearer is HTTP
`401`; a row outside the bearer's set is JSON-RPC `-32005 unauthorized`. `tools/list` is
filtered per bearer. Send `Accept: application/json, text/event-stream`; the answer is
JSON or an SSE `data:` frame. Details and the full row list:
[`topics/mcp-and-roles.md`](topics/mcp-and-roles.md).

**Writing a plan as a flow.** `Step @who kind: brief; Next @{a} work: … | Other @{b} work: …`
— `;` separates stages, `|` separates parallel members, and a brief holds neither. Kinds:
`work`, `verdict`, `route`, `aggregate`, `loop`. `Desk__command` with `scope: "/"` carries
session verbs (`meta add|role|hat|tools`, `flow define|use`, `parallel <n>`, `goal`,
`plan`, `review`, `clock`, `status`, `cancel`); `scope: ":"` carries wand-level verbs
(`new`, `open`, `agents`, `conversations`). Always stop a live goal with
`Desk__goal {"conv": "<id>", "stop": true}` before replacing it. See
[`topics/workflows-and-teams.md`](topics/workflows-and-teams.md) and the runnable
[`recipes/parallel-team/README.md`](recipes/parallel-team/README.md).

**Making an agent that wakes itself.** Launch with
`wand-agent --config spawn.json --id <id> --agents-dir <dir> --manage`; with
`has_settings: true` the record owns settings (define `flows`, `hats`, `queries`, `caps`
in it — nothing is merged from the user settings file). `queries` support `cmd`,
`mcp` + `tool` + `args`, and `key` (`into: "prompt"` or `into: "workspace"`).
`Keys::set {"key": "mind", "text": "…"}` persists under `.wand/keys/<key>` (4000 chars).
`Clock::every` spans `5s`..`7d`; `wake: "changed"` fires once to establish a baseline and
then burns no LLM tokens until output changes; `fresh: true` starts a wake with one
non-system message; schedules live in `.wand/schedules/<session>.json`. See
[`topics/clocks-and-daemons.md`](topics/clocks-and-daemons.md),
[`topics/hats-and-queries.md`](topics/hats-and-queries.md) and
[`recipes/headless-daemon/README.md`](recipes/headless-daemon/README.md).

**Keeping state and its limits.** One writer per session via holds under `.wand/holds/`;
`WAND_CHECKPOINT=<git-remote>` pushes uncommitted tree state to `refs/wand/<session>` and
restores it on `Desk__open(<session>)`. Org caps
`{"goals": 3, "concerns": 3, "initiatives": 5}` (each `1..8`) are settable per settings
or spawn record and propagate to children; pushing past a cap loudly displaces the
lowest-priority entry with `"why": "over the cap of <N>…"` in `dropped`. See
[`topics/org-caps-and-modes.md`](topics/org-caps-and-modes.md).

**What a command may do.** Shell hands (`Ops::exec`, a watch, a clock's `run` check, the
toolchain and git hands) run in a kernel sandbox, on by default: writes stay in the tree
(never its `.wand/`), no secret is read, no host but loopback is reached. A fetch, a push
or an install asks to leave with `Ops::exec` `"outside": true` (the person is asked, every
time), or the settings list `sandbox.hosts` and the command goes through the agent's
proxy (on Linux by `wand-relay`, installed beside `wand-agent`). Rules answer before any
judge: `sudo` and `curl … | sh` are refused, `git reset --hard` asks, git reads and the
tree's toolchain run; `Admin__rules` lists them. The first log line and `agent.json` say
`sandbox on`, `off` or `unavailable`. See
[`topics/troubleshooting-and-gotchas.md`](topics/troubleshooting-and-gotchas.md).

**When something is refused.** Exit code `3` on a duplicate live id; `401` is the bearer,
`-32005` is the row; a clock under `5s` is refused; a `;` or `|` in a brief splits a step;
a goal replaced without stopping leaves the old plan stepping; `Operation not permitted`
or `Could not resolve host` from a command is the sandbox. The catalogue is
[`topics/troubleshooting-and-gotchas.md`](topics/troubleshooting-and-gotchas.md).

## Drive it from a script

[`recipes/mcp-driver/drive_mcp.py`](recipes/mcp-driver/drive_mcp.py) is a zero-dependency
Python 3 client (stdlib only): it finds `agent.json`, reads the bearer from the file the
record names, speaks Streamable HTTP MCP, and exposes the rows an operator needs —
`agents`, `info`, `tools`, `call`, `command`, `goal`, `org-goal`, `tail` and `smoke`. Its `smoke`
subcommand asserts the same gates this handbook ships with. Usage and exit codes:
[`recipes/mcp-driver/README.md`](recipes/mcp-driver/README.md).

## Verify this handbook

`sh ./verify_handbook.sh` is the repository's own gate: manifest paths, the token budgets
of [`HAT.md`](HAT.md) and this file, relative markdown links, recipe JSON validity, the
Python driver's compile check, a privacy scan, and (when `wand-agent` is on PATH, or with
`--live`) a live boot of [`recipes/headless-daemon/spawn.json`](recipes/headless-daemon/spawn.json)
in `/tmp` asserting `operating == "local"`, a single `/mcp` URL, HTTP `401` on a bad
bearer, and the `tools/list` counts `org == 4`, `observer >= 17`, `full >= 40`. Pass
`--no-live` to skip the boot. It exits non-zero on any failed gate.

## Provenance

Every fact in this handbook is grounded in `wand` (`../README.md` and `../core/`,
`../loop/`, `../agent/`, `../legs/` sources) and verified live by
[`verify_handbook.sh`](verify_handbook.sh). The machine-readable manifest of all files
and their keywords is [`index.json`](index.json).
