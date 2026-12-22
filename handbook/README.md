# `wand` Agent Handbook

A compact, progressive-disclosure, self-verifying handbook for **`wand`** at commit
`fe83c8f` (`nightly-2026-12-19-10-gfe83c8f`, built with `hale 0.51.0`) — enough to
discover, configure, drive and troubleshoot `wand` in minutes, without reading the whole
source.

## What is in here

| Tier | File | Use it when |
|---|---|---|
| 0 | [`HAT.md`](HAT.md) | You want the always-on hat (one fenced `markdown` block, `<= 1500` approx tokens) to paste into an agent. |
| 1 | [`HANDBOOK.md`](HANDBOOK.md) | You need the map, the fast facts and the links to go deeper (`<= 4500` approx tokens). |
| 2 | [`topics/`](topics/mcp-and-roles.md) | You are doing one job and want that card only. |
| — | [`recipes/`](recipes/headless-daemon/README.md) | You want something runnable, copy-pasteable, with its config. |
| — | [`index.json`](index.json) | A tool or agent wants a machine-readable manifest of every path and keyword. |

Topic cards (six, one per area):

- [`topics/mcp-and-roles.md`](topics/mcp-and-roles.md) — the one `/mcp` door, the three
  bearers, admission and refusals, the named `Desk__*` `Admin__*` `Org__*` rows.
- [`topics/workflows-and-teams.md`](topics/workflows-and-teams.md) — flow grammar, goal
  running, parallel members, teams and participants, plan mode.
- [`topics/hats-and-queries.md`](topics/hats-and-queries.md) — hats as files, `queries`,
  keys, the organization as a hat section.
- [`topics/clocks-and-daemons.md`](topics/clocks-and-daemons.md) — `Clock::every` /
  `Clock::wait`, waking on a change, headless launch and records.
- [`topics/org-caps-and-modes.md`](topics/org-caps-and-modes.md) — operating mode with the
  one switch, holds, checkpoints, the status record and its caps.
- [`topics/troubleshooting-and-gotchas.md`](topics/troubleshooting-and-gotchas.md) — starts
  that refuse, clocks that never fire, bearers that 401, flows that split wrong.

Recipes (four, each with its files):

- [`recipes/headless-daemon/README.md`](recipes/headless-daemon/README.md) + [`spawn.json`](recipes/headless-daemon/spawn.json) — an all-day `wand-agent` with a hat, keys and a clock.
- [`recipes/mcp-driver/README.md`](recipes/mcp-driver/README.md) + [`drive_mcp.py`](recipes/mcp-driver/drive_mcp.py) — a zero-dependency Python 3 client for the MCP door.
- [`recipes/parallel-team/README.md`](recipes/parallel-team/README.md) + [`workflow.txt`](recipes/parallel-team/workflow.txt) + [`setup_commands.json`](recipes/parallel-team/setup_commands.json) — a two-member parallel stage, installed over `Desk__command`.
- [`recipes/workspace-sync-monitor/README.md`](recipes/workspace-sync-monitor/README.md) + [`spawn.json`](recipes/workspace-sync-monitor/spawn.json) — a periodic tree-versus-docs drift monitor that wakes only on a change.

## Quick start

```sh
# 1. Read the hat, paste it as your agent's standing hat.
#    HAT.md is one fenced markdown block; the body is what goes in.

# 2. Boot the headless recipe in the tree the agent should work in, then wait for
#    <agents-dir>/<id>/agent.json — never for a log line.
wand-agent --config recipes/headless-daemon/spawn.json \
           --id watchtower --agents-dir /tmp/wand-agents --manage

# 3. From another shell, drive it over the single role-based /mcp door.
python3 recipes/mcp-driver/drive_mcp.py info  --record /tmp/wand-agents/watchtower/agent.json
python3 recipes/mcp-driver/drive_mcp.py tools --record /tmp/wand-agents/watchtower/agent.json --bearer token.org
python3 recipes/mcp-driver/drive_mcp.py command --record /tmp/wand-agents/watchtower/agent.json \
        --conv c1 --scope / --text "parallel 2"
python3 recipes/mcp-driver/drive_mcp.py smoke --record /tmp/wand-agents/watchtower/agent.json
```

The record names the MCP URL (one door: `mcp`, `mcp_control` and `mcp_org` are the same
URL) and the bearer files; read the bearer from the file, never from a script. A wrong
bearer is HTTP `401`; a row the bearer does not hold is JSON-RPC `-32005 unauthorized`.
[`topics/mcp-and-roles.md`](topics/mcp-and-roles.md) has the row table.

Operating mode is one switch, `--upstream <where>` or `WAND_UPSTREAM`; omitted means
`LOCAL` with state under `.wand/` in the tree. `WAND_STORE` and `--launch-backend` are
gone — do not pass them.

## Progressive disclosure: how to use this handbook without reading it all

1. **Always on:** [`HAT.md`](HAT.md) — the Tier-0 rules that are expensive to get wrong.
2. **Then:** [`HANDBOOK.md`](HANDBOOK.md) — the map and the fast facts that decide a next
   step, each linking to exactly one card.
3. **Only when you act:** open the one topic card, or the recipe, for the job in front of
   you. Every card is self-contained.
4. **For a tool:** [`index.json`](index.json) lists `hats`, `topics` and `recipes` with
   keywords and paths, so a harness can resolve the right card without an index lookup on
   disk. Its `schema_version` is `1`, `handbook_version` `"1.0.0"`, `wand_version`
   `"fe83c8f"`.

Budget rule: a card that grows past its budget is a bug — trim, do not append.

## Verify it

```sh
sh ./verify_handbook.sh            # all static gates; the live smoke runs if wand-agent is on PATH
sh ./verify_handbook.sh --no-live  # static gates only
sh ./verify_handbook.sh --live     # require the live wand-agent boot (fails if wand-agent is missing)
```

The script is POSIX shell plus stdlib `python3`. It checks:

- `index.json` — schema fields and that every referenced path exists on disk;
- the token budgets — [`HAT.md`](HAT.md) fenced body `<= 1500` approx tokens (where
  `ceil(len/4)`), [`HANDBOOK.md`](HANDBOOK.md) `<= 4500`;
- zero broken relative markdown links across every `.md` file in the tree;
- valid JSON on every recipe `.json`, `python3 -m py_compile` on
  [`recipes/mcp-driver/drive_mcp.py`](recipes/mcp-driver/drive_mcp.py), and that no removed
  switch is recommended;
- privacy — no personal home paths, no internal hostnames, no real tokens;
- the optional live boot: `wand-agent` in a `/tmp` directory against
  [`recipes/headless-daemon/spawn.json`](recipes/headless-daemon/spawn.json) (patched with a
  temp workspace and a dummy gateway, so no LLM is called), asserting `operating ==
  "local"`, `mcp == mcp_control == mcp_org`, HTTP `401` on a bad bearer, and the
  `tools/list` counts `org == 4`, `observer == 17`, `full >= 40`; then it shuts the agent
  down and removes the `/tmp` directory.

Exit code `0` means every gate passed; any failure names the gate and exits non-zero. The
same gates are asserted by `drive_mcp.py smoke --record <agent.json>` against a live agent.

## Hygiene

Tracked files hold no personal usernames or home paths, no private hostnames and no real
credentials — the only secrets are bearer files read at run time, and the recipes use
loopback placeholders (`http://127.0.0.1:8787/v1`) and synthetic token names.

## Provenance

Facts are grounded in `wand` (`../README.md`, `../core/`, `../loop/`, `../agent/`,
`../legs/`), verified live by [`verify_handbook.sh`](verify_handbook.sh).
