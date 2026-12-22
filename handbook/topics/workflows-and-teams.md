# Workflows and parallel teams (`wand fe83c8f`)

Writing a plan as a flow, running it as a goal, and putting several voices (or child
agents) on one stage. Grounded in `../README.md` ("Flows", "Who performs a step",
"Delegation", "Members in parallel", "Participants", "Plan mode", "Proposals") for
`wand fe83c8f` / `nightly-2026-12-19-10-gfe83c8f`.

## The grammar, exactly

```
Step @who kind: brief; NextA @{a} work: … | NextB @{b} work: …
```

- `;` separates **stages**. `|` separates **members of one stage**, which is done when
  every member is. `|` and `;` are structural: **never write either inside a step brief**
  — a brief holds neither (a `;` in a brief silently makes another stage, a `|` another
  member).
- `kind` is `work` or `verdict`, or one of three for a plan written on the fly:
  - `aggregate` — reads what the previous stage's members found.
  - `route` — names the step that runs next through `next: <Step>` at the head of its
    `Work::done`.
  - `loop` — runs again while its `Work::done` begins with `again`.
- `@who` decides who performs the step:

| `@who` | Who runs it |
|---|---|
| `@main`, or a name the session does not know | the main thread |
| `@{name}` naming a participant (a kept roster entry joins) | that participant: own thread, own brief, hat, role and hands |
| a hat's name alone | the step under that hat |
| `@agent` | a **child** `wand-agent`, started in the same tree on the step's brief |

This is the same grammar Hale's organizations use for durable workflows, so a flow that
worked here can be kept there unchanged.

## Where a flow lives

- `/flow list` names the catalog (`research`, `review`, `triage` among them; `bare` is the
  unopinionated one: main thread alone, no planner naming the session or picking a flow,
  no guard reading tool results, no ops model ruling on commands, so the person rules).
- `/flow use <name>` installs one; `/flow define <name>: <steps>` keeps your own in the
  settings (capped at **16 saved flows** — when full, `Desk__command` `flow define` still
  returns `{"ok": true}` while dropping the new entry, so reuse an existing flow name or
  inspect saved flows); `/workflow bare` sets one session to the bare workflow; the default
  workflow is a settings field.
- `/goal <objective>` runs the chosen flow stage by stage. With no flow chosen the planner
  writes the plan. The strip across the screen shows stages; under a goal the plan pane
  draws each step's state and result.
- Over MCP the same verbs are `Desk__command` (`scope: "/"`, e.g. `flow define`,
  `flow use`, `goal`, `plan`, `review`, `cancel`, `parallel`) and `Admin__plan_show`,
  `Admin__plan_amend`, `Admin__propose_flow`, `Admin__propose_plan`, `Admin__team_show`.

## Running members side by side

- The members of a stage run at once, each a turn of its own, up to the `parallel` setting
  (two by default, also `--parallel`); `/parallel <n>` sets a session's own limit. Host
  config may hold every session to a `parallel_max`.
- A member that settles frees its place for the next unstarted member; the stage settles
  when every member has, and the planner is asked once for the stage.
- **A failed member fences its stage**: running members are cancelled, unstarted ones
  skipped, children included. A refused dial or a 502/503/504 with no wait named is retried
  three times (3, 9, 27 s) before the turn fails; a 503/429 with `Retry-After` waits for the
  model instead, up to half an hour at a time, four times.
- Parallel members have **isolated histories**: in-flight sibling turns are excluded from
  what a member reads until they settle, so siblings do not read each other's half-written
  work. Inspect exact per-turn model inputs in `.wand/calls/<conv>/t<N>-r<R>.json`.
- Two members that need the person at once queue their asks oldest first, and every answer
  names the ask it is for.
- A delegated `@agent` member is an ordinary agent: listed by `:agents`, attachable, its
  last reply becomes the member's result, and it is ended when it settles.

## Teams, participants and rosters

A session is born with five threads behind its one transcript: `main`, `planner`, `guard`,
`ops`, `admin`, each a role and a purpose; `/meta` lists them. Everything below is a
`Desk__command` session verb (`scope: "/"`):

- `/meta on` adds a sixth, `meta`, a second perspective that reads the conversation so far
  and checks in, addressing the person, every four turns or twenty minutes. `/meta every
  meta 8 60` changes the cadence, `/meta now` asks at once, `/meta off` quiets it.
- `/meta add <name>: <brief>` adds a participant of your own; `/meta brief <who>: <text>`
  reshapes it; `/meta hat <who> <name>` puts a hat on it; `/meta role <who> <role>` moves
  the voice it speaks in; `/meta every <who> 0 0` turns off unsolicited check-ins
  (**recommended for workflow-only specialists**, because `meta add` defaults to checking
  in every 4 turns or 20 minutes); `/meta save <who>` keeps it in the roster so
  `/meta add <who>` brings the same participant, hat and cadence into any later session.
- `/meta tools <who> …` narrows a participant's toolset, never widens it: `reads` leaves
  the hands that change nothing, `files git` two families, `-Ops::exec` everything but the
  shell, `+Files::write` gives one back, `none` takes all, `all` is the session's again.
  A step's verdict (`Work::done`, `Work::fail`) is never narrowed away. A participant
  checking in by itself holds only the reads of its toolset.
- A prompt that starts `@scout` is a turn of that participant's own thread, with its hat,
  its role and its hands; `:pov <name>` (or `v` on its row) reads the session as it sees
  it, down to its own events and calls. For `ops`, `guard`, `planner` that is every ruling
  and guess they made.

## Plan mode and proposals

`/plan` turns the prompt to the planner (`plan >`), a conversation about two things: the
team (who is in the session, the role, hat, hands and cadence of each) and the workflow
(the plan's steps, and flows kept for later). The planner **changes nothing itself**: what
it would change arrives as a proposal for the team, the plan or a flow, and waits.

- `/review` lists proposals; `a` approves, `x` rejects, `e` rewrites on one line first.
- A proposal is checked before the person sees it (a role that is no role, a hat that does
  not exist, a participant never added, a built-in dropped are refused and the planner is
  told why). Approving one runs exactly the verbs it shows.
- The `proposals` setting is `review` by default; `apply` lets a proposal take effect as it
  arrives.
- `plan_large` (off by default) sends a change request at least that many characters long
  to the planner before any work starts; a declined one leaves the change-request template
  for the person to prompt on.
- Over MCP: `Admin__team_show`, `Admin__propose_team`, `Admin__propose_plan`,
  `Admin__propose_flow` — the same rows, and the person still reviews.
- **Headless / MCP driver gotcha (`proposals: "review"`):** `Admin__propose_team` and
  `Admin__propose_flow` queue a TUI proposal that flashes for interactive review (and
  `Desk__command` `review approve/reject` opens the TUI review page rather than
  dismissing it programmatically). When an MCP driver already has authority to configure
  the session's team and workflow directly, use **`Desk__command` (`scope: "/"`)** with
  `meta add <name>: <brief>`, `meta role`, `meta hat`, `meta tools`, `flow define <name>:
  <steps>`, and `flow use <name>` — they take effect immediately with no pending TUI
  proposal.

## Two rules that bite

- **Stop a live goal before replacing it.** Always send
  `Desk__goal {"conv": "<id>", "stop": true}` before a new goal, or the old plan keeps
  stepping.
- **A stage's member fails the stage.** If one member cannot finish, the stage is fenced;
  re-plan deliberately rather than expecting siblings to carry on.

## Next

- Runnable team: [`../recipes/parallel-team/workflow.txt`](../recipes/parallel-team/workflow.txt)
  and [`../recipes/parallel-team/README.md`](../recipes/parallel-team/README.md).
- What the participants wear: [`hats-and-queries.md`](hats-and-queries.md).
- Which rows a bearer may call: [`mcp-and-roles.md`](mcp-and-roles.md).
