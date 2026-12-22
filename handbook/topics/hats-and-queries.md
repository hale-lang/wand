# Hats, queries and keys (`wand 76b9c8d`)

A hat is the context a speaker wears; a query is a named, repeatable fetch a hat can pull
into its own words; a key is a thread's own text, read back at the next turn. Grounded in
`../README.md` ("Hats", "A hat is a file", "Queries", "Keys: a thread's own words,
read back", "Status and the organization") for `wand 76b9c8d` /
`nightly-2026-12-22-2-g76b9c8d`.

## What a hat is

Every speaker wears one, the main thread included, and the default hat is empty. A hat
names who the speaker is speaking as and its standing instructions, and — when it names
one — the role it speaks in. Hats stack (`/hat backend+hale` wears both, in that order);
the first one that names a role decides it. `hale` ships as the Hale primer for a session
outside a Hale repository; define a hat of the same name to replace it.

Session verbs (`Desk__command`, `scope: "/"`): `/hat define <name>: <text>`,
`/hat <name>` (on the main thread), `/hat off`, `/hat role <name> <role>`,
`/hat drop <name>`, `/hat refresh [who]`, `/hat loads`, `/hat allow <name>`. A
participant wears one with `/meta hat <who> <name>`. `:hats` and `:participants` are the
catalogs; on screen, enter on a hat row lists its sections, their sources and when they
load, and any editor may change the file.

> **Live-daemon gotchas:**
> - Editing `~/.config/wand/hats/<name>.md` directly on disk while a `wand` daemon is running can be overwritten by the daemon's in-memory cache on the next settings write (`flow define`, `hat role`). Always update live hats through `/hat define <name>: <text>` and `/hat role <name> <role>`.
> - A hat's `role:` front matter overrides `/meta role <who> <role>`. To cordon one specialist onto another role (e.g. `think.deep` / Qwen) with the same instructions, either omit `role:` from the shared hat or define a twin hat (e.g. `hale-qwen` with `role: think.deep`).

## A hat is a file

Each hat is `~/.config/wand/hats/<name>.md`: optional front matter naming its role, then
sections. A hat with no heading is one section of plain words, a prompt, and that is the
default.

```markdown
---
role: do.standard
---
# who you are
You own the service layer. Prefer small changes.

# conventions
<!-- source: file:docs/CONVENTIONS.md -->

# open work
<!-- source: cmd:gh issue list --limit 10 | every turn -->
```

A section may take its words from a source instead, written as one comment line under its
heading. Sources: `file:` (in the working tree, or `~/` or absolute), `cmd:` (a shell
command in the working tree, ten seconds at most), `url:`, `hat:` (another hat's own
words), `mcp:` (a server the settings already hold: `mcp:notes/notes://team/rules` reads
a resource, `mcp:notes/lookup {"q": "deploy"}` calls one of its tools and takes the text
it answers), and any scheme the settings name under `sources`
(`{"dna": {"command": "prog section {arg}"}}` — the argument is passed as one argument,
never through a shell).

- A sourced section loads when its wearer first takes a turn and is kept in the session's
  record from then on, so a reopened session reads the same. `| every turn` loads it at
  each turn instead, placed last in the prompt so what does not change stays cached. Words
  written in the file itself are read at every turn.
- `/hat refresh [who]` forgets what was loaded (for one wearer or all) and the next turn
  loads it again; `Admin::hat_refresh` is the same over MCP.
- A `cmd:`, `url:` or `mcp:` *call* runs only once the person allows it: `/hat allow
  <name>` approves the sources that hat has now, and a rewritten source waits again. A
  source that fails or waits leaves its section out of the prompt and says why in the
  events, once.
- A hat kept in `settings.json` by an earlier wand is given a file the first time the
  settings are read.
- `wand-legs` gives each agent it starts the hat of the Work it claimed, sectioned from
  the head (`dna:<attempt>/<part>` served by `wand-legs section`: `position`, `practices`,
  `work`, `history`, `hands`).

## Queries

A query is a named, repeatable fetch kept in the settings (`queries`, by name — the same
place `endpoints`, `mcp` servers and `hats` are kept). Under `has_settings: true` the
spawn record (`--config spawn.json`) is reloaded over the person's settings, so define
`queries`, `hats`, `flows` and `caps` **in `spawn.json`** for a headless agent.

A query is one of three kinds:

```json
"queries": {
  "alerts": {"mcp": "merlin", "tool": "search",
             "args": {"query": "level:error", "window": "5m"},
             "refresh": "every_turn"},
  "fresh_main": {"cmd": "git -C repos/svc fetch -q && git -C repos/svc reset -q --hard origin/main && git -C repos/svc rev-parse --short HEAD",
                 "into": "workspace", "timeout": "2m"},
  "mind": {"key": "mind", "refresh": "every_turn"}
}
```

- `mcp` names a server, then `tool` with `args` as a plain JSON object (multi-line values
  are fine), or a `resource`. `cmd` runs a shell command in the tree (multi-line
  commands are fine).
- A hat names a query as `{name}` in its own words, and the query runs as the hat is worn:
  once, at the thread's first turn (`refresh: once`, the default), or at every turn
  (`every_turn`).
- With `into: prompt` (the default), `{name}` becomes the output, cut at `max_chars`.
- With `into: workspace`, the query runs inside the workspace root for what it leaves in the tree (for example fresh `main` in `repos/` before an alert is looked at), and `{name}` becomes only the receipt: exit status plus the last line printed.
- `timeout` is how long a query may run (`10s` by default, up to `30m`). A query is the
  person's own, written in the settings, so it runs without asking. A query in a hat
  fetches whenever the thread wakes; to decide *whether* to wake, a clock names a query as
  its check.

## Keys: a thread's own words, read back

The third kind of query reads a key: a named text the tree keeps, written with
`Keys::set {"key": "mind", "text": "…"}`, and read back wherever the person's hat puts
`{mind}`. With `refresh: every_turn` a thread is told at each turn what the key holds and
changes what it is told next turn by writing it: notes to its later self, a standing
decision, what it learned. The words live outside the thread, so they outlast a compaction,
a clock's fresh wake and a restart of the agent.

- The person decides where a key is read (the query and the hat); a thread changes a key's
  words, never where they land.
- Words grant nothing: the hands and the scope stay the settings'.
- A key holds at most 4000 characters, written whole; writing nothing clears it. The
  receipt says what it held before, and the write is in the turn's record like any call.
- Keys are the tree's, under `.wand/keys/<key>`: every thread in the tree that holds
  `Keys::set` writes the same ones. A clock whose check is a key query wakes when the key
  changes.

## The organization as a hat section

A section whose source is `org:` reads the organization as its wearer sees it
(`org:view` one level each way, `org:self`, `org:parent`, `org:children`, or one key such
as `org:parent/goals`), once or every turn as the section says. A line
`<!-- wake: parent/goals, children/concerns -->` says which keys of which scopes wake the
wearer when they change. What a thread was born with is its brief, not news. Every thread
that keeps a record wears the hat `org_hat` names under its own; the built-in `member`
reads `org:view` every turn and wakes on its goals and its children's concerns, and
`org_hat: ""` wears none. Attached to an organization, `org:chart` reads the position's
thoughts and `chart/goals` wakes on it; the built-in `member` hat does both.

## The tree's own notes (`AGENTS.md`, `CLAUDE.md`)

`wand` reads neither unless told to. `"tree_hat": "tree"` in the settings names the
built-in hat `tree`, which every thread that holds the hands then wears under its own: it
reads `AGENTS.md` and `CLAUDE.md` at the tree's root when they are there, at a thread's
first turn, kept in the session's record (`/hat refresh` reads them again). The default
is `""`: none. A hat of your own named `tree` takes the built-in's place; `off` is none.
Child agents inherit the setting.

## Cost notes

A hat section sourced `| every turn` is re-sent each turn; keep it short or put it last.
A quiet clock check spends no tokens, and `wake: "changed"` always fires once to establish
a baseline before ticking for free.

## Next

- Runnable daemon: [`../recipes/headless-daemon/spawn.json`](../recipes/headless-daemon/spawn.json)
  and [`../recipes/headless-daemon/README.md`](../recipes/headless-daemon/README.md).
- Monitoring with keys: [`../recipes/workspace-sync-monitor/spawn.json`](../recipes/workspace-sync-monitor/spawn.json).
- Clocks and daemons in depth: [`clocks-and-daemons.md`](clocks-and-daemons.md).
