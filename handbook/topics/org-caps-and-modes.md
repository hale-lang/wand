# Org state, caps and operating modes (`wand fe83c8f`)

Where an agent's state is kept, how it is told where that is, and how its organization
record is written and capped. Grounded in `../README.md` ("Operating modes", "Where
an agent's state is kept", "Status and the organization", "Under an organization") and
`core/status.hl`, `core/settings.hl`, `core/registry.hl` for `wand fe83c8f` /
`nightly-2026-12-19-10-gfe83c8f`.

## Operating modes: one switch

`wand` runs in one of three modes and says which wherever it shows: the first line of an
agent's log, `operating` and `upstream` in its registry record, `Org__identity`,
`/status`, the `:agents` table, and the badge at the top right of the screen. `wand mode`
(and `wand-agent mode`, `wand-legs mode`) prints how a command would run and exits.

| Mode | `--upstream` | What an agent knows is kept |
|---|---|---|
| **LOCAL** | left out, or `local` | the files under the tree's `.wand/`: one machine is the whole story |
| **REMOTE** | `postgres://<role>@<host>:5432/<db>?sslmode=verify-full&…&vault=<slot>`, or `https://<host>/mcp?token_file=<path>` | an upstream the agent reaches itself: a database, or any server of `Keep` over MCP |
| **ORG** | `legs`, `legs:<name>` | this machine's `wand-legs`, the host's one bridge to an organization |

- **One switch decides it:** `--upstream <where>`, else `WAND_UPSTREAM` in the
  environment. It is the launcher's word: no setting names it and no agent changes it.
  Nothing is inferred — with no word the mode is LOCAL, and an upstream that does not
  answer is a refusal to start, never another mode. An agent passes its upstream on to
  the agents it starts.
- **`WAND_STORE` and `--launch-backend` no longer exist.** Do not recommend them; if a
  note mentions them it is stale. The `--upstream` switch replaced both.
- ORG: `wand-legs` serves the `Keep` surface on loopback and registers its door beside
  the agents (`<agents>/.legs/`), which is what `--upstream legs` finds (`legs:<name>`
  when a machine runs more than one). With no legs registered the agent refuses to start
  ("no wand-legs on this machine serves agents an upstream"). Agents the legs start for
  a claim run in ORG mode, and the legs put every such agent on the organization's
  nerves. `wand-legs` is configured by `--positions position:<name>,…`, `--operator
  person:<name>`, `--subtree position:<root>,…`, `--tree <path>`, `--hale <path>`; a
  `legs` section in the spawn record carries the same.
- The password is never in the DSN: `vault=<slot>` names the vault slot
  (`~/.cache/hale/vault/<slot>`, mode 600) that holds the role's password, revealed into
  the handshake and never held on disk. `sslrootcert` is the CA for `verify-full`,
  percent-encoded.
- The state space is the tree's own: its git origin as `github.com/you/project`, or the
  directory name, kept in `.wand/space` once known; `&space=<name>` says otherwise.

## Single writer, holds and checkpoints

- **Everything kept has one writer, in every mode.** A session's record and its clocks
  (`schedules/<session>.json`) belong to the agent that took that session; a second
  agent reads the session, starts no turn in it, and is told who holds it. In LOCAL mode
  the holds are files under `.wand/holds/`. In REMOTE mode an id is held in the store
  and renewed while the agent runs; a start under an id another machine holds is refused
  until that hold lapses (`&ttl=<seconds>`, 30 by default), and a replaced writer writes
  nothing.
- **`WAND_CHECKPOINT=<git remote>`** covers a tree that is not committed: at each turn's
  end the tree as it stands (what git would add, so nothing ignored) is committed under
  the session's own ref, `refs/wand/<session>`, and pushed there. No branch, index or
  `HEAD` moves. Opening that session in a clone elsewhere fetches the ref and puts the
  uncommitted files back before a turn of it runs; a tree with changes of its own is
  left alone and says so. The remote is the launcher's word, in the environment — no
  setting names it.
- A turn cut off by a quit resumes when the session is reopened within `resume_within`
  minutes (default 15; `0` never resumes by itself).

## The status record and its caps

Every agent keeps a status record and so does each participant of its session: typed
fields — a line, a count, a gauge (`2/3`), a state, a gate (a question someone must
answer), a pointer, or a short list. A record holds at most 24 fields. The thread writes
with `Status::set`, `Status::clear` and `Status::entry`; a reader reads how alive it is
from when it last spoke (live, quiet, stale).

- A parent writes **goals** in its own record, each bound to one child (`to`); a child
  writes **concerns** in its own, raised to its parent; anyone writes **initiatives**
  about itself.
- **Caps are configurable**, per position, in settings or `spawn.json`:
  `"caps": {"goals": 3, "concerns": 3, "initiatives": 5}` — those are the defaults, and
  each may be set between **1 and 8** (the list's own bound). A focused position holds
  few; a triage one holds more. An agent's children take its caps with its settings.
- **Over the cap is loud, never silent.** A new entry past the cap pushes out the least
  urgent entry (the older of two counts as more urgent, and `pri` is `1` most urgent to `3`), and
  the drop is recorded in `dropped` with `"why": "over the cap of <N>"`, visible in
  `Org__status` and in the `Status::entry` receipt. The drop stays in the record where
  both parent and child see it. A receipt says what it did: the entry's id, the rank it
  holds, and anything a cap pushed out.
- A thread sees one level each way and never a sibling's: the goals bound to it and its
  parent's line, its own record, each child's line and concerns.
- From the screen: `/status`, `/status answer <record> <words>` (answers a record's
  question; the gate goes and the thread hears it as you speaking), `/status goal <words>`
  (binds a goal of yours to the agent). `ctrl-g` opens the `org` pane, `enter` on a
  question readies `/status answer`.
- Records travel as far as the agent does: in the session they are a topic, and each
  agent's directory keeps them beside `agent.json` as `status.json`. Under an organism
  the legs publish each record as `WAND_STATUS`; agents outside wand can join read-only
  by writing plain `<name>.status` files into the folder `ui.sync_dir` names.
- Attached to an organization, the agent writes the chart through the toolchain's own
  verbs (`hale dna work concern`, `initiative`, `thought-drop`, `thoughts`, from
  toolchain v0.47.0) and reads the position's thoughts every half minute into a `chart`
  record (`org:chart` in a hat, `chart/goals` wakes on it). The built-in `member` hat
  does both (and watches `parent/goals`); on a clock-only daemon that should ignore org
  goal wakes, set `"org_hat": ""` in `settings` so pushing or displacing `Org__goal`s does
  not burn extra LLM turns. On a toolchain without the verbs the trouble is said once.

## The Org surface

`Org` is served over MCP at the agent's one door, to its own bearer or the `org` one:
`Org__identity` (id, host, tree, parent, position, charter, members), `Org__status` (the
records it can see), `Org__goal` (a goal for the agent from above: `text`, `pri`, or
`drop` one — kept in the record above it), `Org__answer` (an answer to what the agent
needs: `id` of the record, `words`; the asker hears it at once). Reading
`Org__identity` / `Org__status` steers nothing and needs no ring; `Org__goal` and
`Org__answer` are writes and need `--manage` on the caller's agent. See
[MCP and roles](mcp-and-roles.md) for the bearer table and bucket counts.

Related: [clocks and daemons](clocks-and-daemons.md),
[troubleshooting](troubleshooting-and-gotchas.md).
