# wand

[![ci](https://github.com/hale-lang/wand/actions/workflows/ci.yml/badge.svg)](https://github.com/hale-lang/wand/actions/workflows/ci.yml)
[![nightly](https://github.com/hale-lang/wand/actions/workflows/nightly.yml/badge.svg)](https://github.com/hale-lang/wand/actions/workflows/nightly.yml)

A coding harness in a terminal, written in [Hale](https://hale-lang.org).

![A session in flight: a Hale task answered with tool rows, the events and the toolset live, and a participant added mid-conversation](docs/gifs/session.gif)

## What you get

- **An agent and a screen, apart.** `wand-agent` runs one session headless;
  `wand` is the screen: it starts one, or attaches to any running agent
  by id, on this host or another. Quit the screen and the agent keeps going.
- **Roles, not models.** The loop asks for `do.standard`, `think.deep`,
  `think.quick` or `decision`. A settings table binds each role to a model
  on your gateway. Swap the gateway or the models and nothing else changes.
- **Any OpenAI-compatible gateway.** Chat completions with tools and
  streaming: voice, OpenRouter, OpenAI, Ollama, LM Studio, vLLM, llama.cpp.
- **Several threads behind one conversation.** `main` does the work;
  `planner` picks the workflow, suggests your next prompt, names the session
  and runs goals; `guard` reads every tool result before `main` sees it;
  `ops` rules on every shell command before it runs; `admin` reconfigures
  the harness in conversation; `meta` checks in from a second perspective.
- **Typed hands.** Every tool the model may call is a row of a typed
  surface: the compiler writes the schemas and decoders, a malformed call is
  a receipt, not a crash. Files, search, edits, the repo's own check, test,
  build and format, git, web, a shell behind a ruling.
- **A policy per hand.** Declared, ask, or denied, set from the screen one
  hand at a time, with an approve mode on top (`ask`, `auto`, `all`).
- **Goals and workflows.** `/goal` runs a plan of steps, written by the
  planner or chosen from a catalog (`/flow use research`). Stages,
  parallel members, verdicts, routes and loops, in one small grammar. The
  plan is a live graph on screen.
- **Parallel members.** The members of a stage run at once, up to a limit,
  each a turn of its own; a failed member fences its stage.
- **One event log.** Prompts, model calls, tool calls, verdicts, plan
  changes and asks are rows of one log; every pane is a view of it, and it
  persists under `.wand/` in the tree.
- **Attach from anywhere.** `:agents` lists the agents on a host; a screen
  follows a live one, or opens a gone one's record. With the legs (see Under an
  organization) the same works across hosts.
- **MCP.** The agent serves its session commands, its admin surface and its
  place in an organization as one MCP door on loopback, under roles, so an
  outside agent can read, steer or reconfigure a session under the same
  policy, and a supervisor or an observer sees only its own rows.
- **Not placed yet is not an error.** A gateway's `503` with `Retry-After`
  is a wait shown on the turn, retried, not a failure.
- **Laws the compiler checks.** The screen never dials or spawns, the hands
  never hold a credential, one publisher per topic, the desk is the one way
  in. `hale verify` refuses a build that breaks one.

## Why this one

- Models are configuration, never code. Change your gateway on a Tuesday.
- Every call, result and ruling is in the log, in the screen, in the file.
- Hands are a typed surface, so the model's tool list, the docs it reads and
  the decoders are one definition, generated.
- A plan is data in a grammar that already exists, so a plan that worked can
  be kept.
- Two processes and a record on disk, so a crash loses a turn, not a day.

wand is early; what is below is what it does today, and the end says where
it is going.

## Installing

One line on either platform; it detects the machine, verifies the sha256
and puts `wand`, `wand-agent` and `wand-legs` in `~/.local/bin`
(`WAND_INSTALL` changes where):

```sh
# macOS (Apple Silicon; an Intel Mac runs the arm64 build under Rosetta)
curl -fsSL https://raw.githubusercontent.com/hale-lang/wand/main/install.sh | sh

# Linux (x86_64 with AVX2, or arm64; glibc 2.39 or newer)
curl -fsSL https://raw.githubusercontent.com/hale-lang/wand/main/install.sh | sh
```

Without `WAND_VERSION` that is the latest release, or the newest nightly
while there is no release yet, and it says which; `WAND_VERSION=nightly`
takes the newest nightly, `WAND_VERSION=v0.2.0` a release. Then, in a
repository, `wand`: the first run walks you through the gateway, the
key and the roles. Running the binaries needs no toolchain; building does.

## Running it

You need a gateway that speaks OpenAI chat completions with tools and
streaming: OpenRouter, OpenAI, or a local server on the same wire (Ollama,
LM Studio, vLLM, llama.cpp), and a key for it where one is needed. Any of
them serves every role. One gateway, [voice](https://github.com/hale-lang/voice),
also offers a decision model and a model listing wand knows how to read;
without a decision model the guard is off and the ops position asks you
about every shell command, which is a fine way to start. A local server
can run on another machine: pick its backend, then type its address. vLLM
takes tools only when it is started with `--enable-auto-tool-choice` and a
`--tool-call-parser` for the model (`deepseek_v3`, `hermes`, …). A command-line
coding tool you already have (claude, codex, and others) can stand in for
a gateway too; see the gateways below.

The installed binaries need no toolchain. To build from source instead,
first what the toolchain builds with: clang, which compiles hale's C
runtime and links every program, and the zlib and OpenSSL headers that
runtime includes. CI installs the same.

```sh
# Debian/Ubuntu
sudo apt install clang lld libssl-dev zlib1g-dev
# macOS: the Command Line Tools carry clang and zlib; OpenSSL comes from Homebrew
xcode-select --install; brew install openssl@3
```

Then, in a clone, the hale release wand is built and tested with,
`[dna] toolchain` in hale.toml. The installer takes the latest release
unless `HALE_VERSION` names one, and puts hale in `~/.hale/bin` without
touching `PATH`, so that directory goes first: an older hale found
earlier on `PATH` fails on today's syntax with parse errors such as
`expected top-level declaration, got Ident("role")`.

```sh
git clone https://github.com/hale-lang/wand && cd wand
curl -fsSL https://hale-lang.org/install.sh \
  | HALE_VERSION=$(sed -n 's/^toolchain *= *"\(v[^"]*\)".*/\1/p' hale.toml) sh
export PATH="$HOME/.hale/bin:$PATH"                # before any other hale
sh toolchain.sh                                    # checks all of the above, says what is missing
hale fetch                                         # vendors the pinned deps
hale build ./agent && hale build ./tui && hale build ./legs
./tui/tui                                          # a screen, and the agent it starts
```

Each program answers `--help` with how it is started and `--version` with
which build it is. The releases and nightlies say their tag and commit; a
build from source says `dev` unless `sh version.sh` stamped the checkout
first (`sh version.sh dev` puts the source back).

`sh toolchain.sh --install` installs the pinned hale itself when
`~/.hale/bin` (`$HALE_INSTALL/bin`) holds another, and changes nothing
else. Any patches in `vendor-patches/` go over the fetched deps, as
[its README](vendor-patches/README.md) says.

A build is tuned to the CPU it is built on, so it may not run on another
machine: one built where there is AVX-512 dies with SIGILL where there is
none. For a binary to take elsewhere, build with `--target-cpu portable`
(`hale build --target-cpu portable ./tui`, and the same for the agent and
legs), as the released ones are: x86-64-v3 (AVX2) on x86_64, generic on
arm64.

Or take a build: every [release](https://github.com/hale-lang/wand/releases)
(`v*`) and every nightly (`nightly-YYYY-MM-DD`, the newest fourteen kept)
carries one tarball per target, Linux x86_64 and arm64 and macOS Apple
Silicon, holding `wand`, `wand-agent` and `wand-legs` with a sha256
beside it.

wand is two processes. `wand-agent` runs one session headless: the loop,
its threads and hands, its record, and a small hub on loopback. `wand`
is a screen: started bare it spawns an agent for the directory it is in and
follows it; started with an agent's id it attaches to that agent, and any
number of screens can follow one agent at once. The screen finds the agent
binary as `WAND_AGENT`, else beside itself as `wand-agent`, else at
`../agent/agent` in this tree. Quitting a screen ends the agent it started;
`:detach` leaves instead and keeps it running, as a job: `:agents` lists it,
a screen attaches to it again and finds any ask it is waiting on back in
the status bar, and `:stop <id>` ends it. An agent another screen started,
or one started by hand, keeps running whatever the screen does.

Agents register under `$WAND_AGENTS_DIR`, else `/opt/hale/agents` when it
exists, else `~/.local/share/wand/agents`: one directory per agent with its
record (`agent.json`: pid, hub address, session, title, state), the token a
screen presents, and the agent's log. An id is one agent's at a time: a
start under the id of an agent that is still running is refused, and the
id of one that is gone is taken over. An agent run by hand takes the same
settings as a screen plus a launch: `wand-agent --brief "…" --mode goal
--allow Files::read,Files::list --approve all` starts on a brief with only
those hands and settles on its own. Configuration is three layers, each
overriding the one below: the settings file, `--config <file>` (a spawn
record with the same field names), then individual flags. A setting
changed while an agent runs (by its admin thread, or an `Admin` row over
MCP) is kept where that agent's settings are kept: in its record, when it
was started by one that carries settings, and in the settings file
otherwise; the flags are laid over either again at each read.

The gateway key lives in a vault slot, a file wand never reads as text:
write the raw key, with no trailing newline, to
`~/.cache/hale/vault/<slot>` with mode 600 (or under `$HALE_VAULT_DIR`),
where `<slot>` is the name the gateway's page shows, such as
`openrouter-key`. A slot that ends in a newline is refused with a message
saying so. The gateway URL, the model per role and everything else
configurable is in `~/.config/wand/settings.json`, which `:settings` edits
from inside the screen.

**More than one gateway.** `endpoints` in the settings names the gateways,
as many as you like and whatever you call them (`keep`, `home`,
`openrouter`), each a backend, an address and a key slot; `gateway` names
the one a role uses when its row says only a model, and a row written
`model@name` sends that role elsewhere: `"decision": "decision@home"`
sends the guard's and the planner's decisions to the gateway called `home`
while `do.standard` stays on the roles' gateway. So two voices, or a voice
and an OpenRouter, serve one session, and a person with spare capacity
lends their decision and reasoning models to another user by sharing an
address and a key. The settings page keeps a row
per catalog, `gateways`, `mcp servers`, `hats` and `participants`, each
opening a page: every gateway as a row of the same words, the roles' one
marked, with a row to add one; enter on a row opens the gateway's page,
where the name, the backend (space cycles the list), the address or
command and the key slot are set one at a time, the vault is checked for
the key, a switch makes it the gateway bare roles use, and a test lists the
models it serves; `d` removes one. `:gateways` goes there directly. The admin sets them with
the `endpoint` and `gateway` settings. A settings file that
names no gateways but a backend, an address and a key slot is read as one
gateway named after its backend. One kind of gateway is not a server at
all: a `cli` gateway's address is a command line (`claude -p`, `codex exec
-`), run once per call in the session's tree with the conversation on its
stdin, its stdout the answer; `{model}` in the command takes the role's
model (`claude -p --output-format json --model {model}`, `codex exec --json
-m {model}`), and a role
written `@name` names none, so the slot and the flag before it go and the
command keeps its own default. A role bound to it works through that
harness's own hands, so wand offers it no tools; the guard still reads what
comes back, and the decision role stays on a voice gateway. A command that prints JSON with its usage (`claude -p --output-format json`, `codex exec --json`, `agy --output-format json -p`) has its tokens, and its cost where it states one, counted in the usage ledger; one that prints plain text is counted by calls, its tokens guessed from the text's size and marked `~`.

**Usage.** Every model call appends one line to a ledger under
`~/.local/share/wand/usage/<day>.jsonl` (`WAND_USAGE_DIR` names another
place, so a shared box can pool its users'): the gateway, the model, the
thread, tokens in and out, and the cost where the gateway states one
(voice's `price_micros`, OpenRouter's `cost`, claude's `total_cost_usd`).
A wrapped command is counted too: its JSON usage when it prints one, else
calls with the tokens guessed from the text's size, marked `~`. `:usage`
shows the last seven days per gateway side by side, a bar a day against
the row's busiest day with the tokens under it, then tokens, calls and
cost for the week, with every gateway summed in an `all` row on top.

**Host-wide limits.** A shared machine holds every agent on it to
`/etc/wand/host.json` (or the file `WAND_HOST_CONFIG` names), whatever a
person's settings say: `max_agents` live at once, `max_turns` running at
once across them, and `parallel_max` for how wide any session fans out.
An agent past the cap refuses to start and says so; a prompt past the turns
cap is declined with the count, to try again when one ends. With no file,
nothing is capped. The host
file may also name `endpoints`: gateways every user on the box may use,
read beneath each user's own (a user's of the same name wins) and never
written into a user's file.

A bare screen starts a new session; `./tui/tui c7` reopens one, as does
`:resume <id>` from inside; `:resume` alone lists the sessions. `:agents`
lists every agent registered on the host, live or gone, with its session,
title and tree: enter on a live one follows it from this screen (the agent
this screen started keeps running), enter on a gone one opens its record
read-only, and `:attach <id>` does the same by name. Opening an
event in the log (`:events`, then enter) shows it in full; for a model call
that is the whole exchange, every message sent and what came back, kept
under `.wand/calls/`.

**Flows.** A session's workflow is written in one small grammar:
`Step @who kind: brief; …`, where `;` separates stages and `|` the members
of one stage, which is done when every member is. (It is the grammar
Hale's organizations use for durable workflows, so a flow that worked
here can be kept there unchanged.) A member's kind is `work` or `verdict`, or one of three for plans on
the fly: `aggregate` reads what the previous stage's members found,
`route` names the step that runs next (`next: <Step>` at the head of its
`Work::done`), and `loop` runs again while its `Work::done` begins with
`again`. `/flow list` names the catalog (`research`, `review` and `triage`
among them; `bare` is the unopinionated one: the main thread alone, with
no planner naming the session, picking a flow or suggesting the next
prompt, no guard reading tool results and no ops model ruling on
commands, so the person rules; set it as the default workflow in the
settings, or `/workflow bare` for one session, and add participants, hats
and flows by hand), `/flow use <name>` installs one, `/flow define <name>:
<steps>` keeps your own in the settings. `/goal <objective>` then runs the
chosen flow stage by stage; with no flow chosen, the planner writes the
plan. The strip across the screen shows the stages, and under a goal the
side column draws the plan as a graph with each step's state and result.
The main thread holds two plan rows under the ask policy, to read its plan
and to amend it; the admin holds them too.
Under a goal the side column stacks the events, the plan, the participants, the hats
and the tools; the participants pane lists the session's threads with the same
scoreboard as the toolset, how many turns each has spoken and how long ago,
its name cooling with the time, lit while it speaks; enter asks the
selected one to check in now, space turns an added one on or off.

**Who performs a step.** `@main`, or no name the session knows, is the main
thread. `@{name}` naming a participant of the session, or one kept in the
roster (it joins), runs the step as that participant: its own thread in the
events and the participants pane, its brief, hat and role, and the hands,
whatever role it speaks in. A hat's name alone runs the step under that hat.
So a stage written `Build @main work: … | Review @{reviewer} verdict: …`
puts two different voices to work side by side.

**Delegation.** A member written `@agent` is handed to a child agent: the
session starts a `wand-agent` on the step's brief in the same tree, with its
own hands, settings and allowance, approving on its own. The child is an
ordinary agent, listed by `:agents` and attachable, and the plan pane names
it beside the step; when it settles, its last reply is the member's result,
the child is ended, and the stage goes on. A member that fails fences its siblings, children
included.

**Members in parallel.** The members of a stage run at once, each as a
turn of its own, up to the `parallel` setting (two by default, also the
`--parallel` flag); `/parallel <n>` sets a session's own limit. A member
that settles frees its place for the next unstarted member; the stage
settles when every member has, and the planner is asked once for the
stage. A member that fails fences its stage: the running members are
cancelled and the unstarted skipped. Two members that need you at once
queue their asks oldest first, and every answer names the ask it is for.
The planner fans a stage out by giving a step `"with": "<Step>"`; the main
thread does the same through its plan rows, with `|` between the members.
The strip and the plan pane light every member that runs.

![A team defined as a flow and run as a goal: the stages across the top, the plan as a graph, one member handed to a child agent](docs/gifs/team.gif)

**A dropped call.** When the gateway refuses the dial, cuts the body off or
answers 502, 503 or 504 with no wait named, the round is asked again, three
times with waits of 3, 9 and 27 seconds shown on the turn, and what the
dropped round had streamed is taken back; only then does the turn fail, and
a failed member fence its stage.

**A model not placed yet.** When the gateway answers a call with `503` or
`429` and a `Retry-After`, the turn is not failed: the row says "waiting for
the model: the gateway says try again in N s", the worker waits as asked,
up to half an hour at a time, and asks again, four times before the turn
fails plainly. A side call (the planner, a title) does not wait; it ends
saying so. A gateway that loads models on demand (voice does) can thus
answer a cold model with a wait rather than an error.

**Participants.** A session is born with five threads behind its one
transcript: main, planner, guard, ops and admin, each a role and a purpose.
`/meta` lists them. `/meta on` adds a sixth, `meta`, a second perspective
that reads the conversation you have had with main and checks in,
addressing you, every four turns or twenty minutes; `/meta every meta 8
60` changes the cadence, `/meta now` asks it at once, `/meta role meta
think.quick` changes its voice, `/meta off` quiets it. `/meta add
<name>: <brief>` adds a participant with a perspective of your own, the
same verbs shaping it. `/meta role admin do.standard` moves a builtin thread to
another role, so the admin or the planner speaks through a different model
than the settings bind to `think.deep`. A check-in lands in the transcript
in its own colour, and stays out of what main reads.

**Plan mode.** `/plan` turns the prompt to the planner: the line reads
`plan >`, the transcript reads as the planner's, and what you type is a
conversation with it about two things, the team (who is in the session,
the role each speaks in, the hat each wears, the hands each may hold, how
often each checks in) and the workflow (the plan's steps, and flows kept
for later). It reads the team, the plan and the tree, talks the shape
through with you, and proposes. It changes nothing itself. `/plan off`
returns to the main thread.

**Proposals.** What the planner would change arrives as a proposal, for the
team, the plan or a flow, and waits. `/review` lists them, and while any
waits an alert blinks at the top right of every page, as it does while a
hand waits for your yes or no. A proposal's page shows what is there now
beside what is proposed: the plan as stages and their members, the team as
its roster and the changes to it, a flow as its stages. A plan or a flow is
drawn first as a small graph, a card a step, the stages side by side with
a rail fanning out to the members of a stage and back in (one stage under
another when the screen is narrow), and a step the plan did not have
before says `new` on its border. `a` approves, `x`
rejects, `e` rewrites it on one line first. A proposal is checked before
you ever see it (a role that is no role, a hat that does not exist, a
participant never added, a built-in one dropped are refused, and the
planner is told why), and approving one runs exactly the verbs it shows,
the ones you would have typed. The setting `proposals` is `review` by
default; `apply` lets a proposal take effect as it arrives. Over MCP the
same rows (`Admin::team_show`, `Admin::propose_team`,
`Admin::propose_plan`, `Admin::propose_flow`) let another harness propose,
and you still review.

**Large change requests.** With the setting `plan_large` set (off by
default), a change request at least that many characters long goes to the
planner before any work starts: it proposes a team and a plan, stages side
by side where the work allows, and you review them as any proposal. A
declined one leaves the change-request template for you to prompt on.

**A participant's toolset.** A participant you add holds the session's own
toolset, and you may narrow it, never widen it: `/meta tools scout reads`
leaves it the hands that change nothing, `/meta tools scout files git` two
families, `/meta tools scout -Ops::exec` everything but the shell,
`+Files::write` gives one back, `none` takes them all and `all` is the
session's again. It holds that toolset when it performs a step of a plan
(the step's verdict, `Work::done` and `Work::fail`, is never narrowed away)
and when you speak to it: a prompt that starts `@scout` is a turn of its
own thread, with its hat, its role and its hands, answering you and
remembering what the two of you said before. When it checks in by itself
it holds only the reads of its toolset, so a second perspective can look
at the tree and never changes it. The toolset is on the participant's page,
is kept with it by `/meta save`, and is a field of a roster entry.

**Point of view.** The transcript is the session's: every turn, whoever
performed it. `v` on a participant in the participants pane (or `:pov
<name>`) reads the session as that participant: the briefs it was given,
what it thought, the calls it made and what it answered, with the events
pane down to its own events. For `ops`, `guard` or `planner` that is
every ruling, check and guess they made. Under a participant you added,
the session is its to work in: the prompt line reads `@<name> >` and what
you type is said to it, and the toolset pane shows the hands it holds,
where `x` takes one from it and backspace gives it back. `v` again, or
`:pov off`, is the whole session.

**Hats.** A hat is the context a speaker wears: who it is speaking as and
its standing instructions, and, when the hat names one, the role it speaks
in. Every speaker wears one, the main thread included, and the default hat
is empty. `/hat define <name>: <text>` keeps a hat, `/hat
<name>` puts it on the main thread of the session, `/hat off` takes it off,
`/hat role <name> think.deep` binds its role, `/hat drop <name>` forgets it.
Hats stack: `/hat backend+hale` wears both, in that order, and the first
one that names a role decides it. `hale` is a hat that ships (the Hale
primer), for a session outside a Hale repository; define a hat of the same
name to replace it.
A participant wears one with `/meta hat <who> <name>`; `/meta brief <who>:
<text>` reshapes its perspective and `/meta save <who>` keeps it, so `/meta
add <who>` brings the same participant, hat and cadence into any later
session. In the prompt a hat is one layer, under wand's own words and
before the task (the same shape Hale's organizations give their hats, so a
hat written here carries over). On screen, enter on a
row of the participants pane opens that participant's page, its hat, role,
brief and cadence, with space cycling the hats kept; `:hats` and
`:participants` are the catalogs, each with a page per item and two rows of
`:settings`.

**A hat is a file.** Each hat is `~/.config/wand/hats/<name>.md`: optional
front matter naming its role, then sections. A hat with no heading is one
section of plain words, a prompt, and that is the default. A section may
take its words from a source instead, written as one comment line under
its heading:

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

The sources are `file:` (in the working tree, or `~/` or absolute), `cmd:`
(a shell command, in the working tree, ten seconds at most), `url:`,
`hat:` (another hat's own words), `mcp:` (an MCP server the settings
already hold: `mcp:notes/notes://team/rules` reads a resource of the
server `notes`, `mcp:notes/lookup {"q": "deploy"}` calls one of its tools
and takes the text it answers) and any scheme the settings name under
`sources` (`{"dna": {"command": "prog section {arg}"}}`: the program is run
with the source's argument as one argument, never through a shell). wand
reads nothing into a heading; what a section is for is the hat's business.

A sourced section loads when its wearer first takes a turn, and is kept in
the session's record from then on, so a session reads the same when it is
reopened. `| every turn` loads it at each turn instead, placed last in the
prompt so what does not change stays cached. `/hat refresh [who]` forgets
what was loaded, for one wearer or all, and the next turn loads it again;
`Admin::hat_refresh` is the same over MCP. `/hat loads` lists what each
wearer holds. Words written in the file itself are read at every turn.
A source that may not be there says so (`<!-- source: file:AGENTS.md | if
present -->`): when it gives nothing the section is left out, nothing is
said of it, and it is asked again the next turn.

A `cmd:` or `url:` source, or an `mcp:` tool call, runs only once you allow it: `/hat allow <name>`
approves the sources that hat has now, and a source that is rewritten
waits again. A source that fails, or waits, leaves its section out of the
prompt and says why in the events, once.

On screen a hat's page lists its sections with their sources and when they
load; enter edits one on a line (`heading :: words`, or `heading ::
source: file:x.md | every turn`), a section saved empty goes, and any
editor may change the file. A hat kept in `settings.json` by an earlier
wand is given a file the first time the settings are read.

**The legs' hats.** `wand-legs` gives each agent it starts the hat of the
Work it claimed, in the parts the organization's record holds: `position`,
`practices`, `work`, `history` and `hands`, each a section sourced from the
head (`dna:<attempt>/<part>`, served by `wand-legs section`), and the
goal is the Work's objective. Nothing of that structure is wand's: it is
the legs' own scheme and hat, and any other backend may bring its own.

![A tour: a session attached to an organization wearing a hat, the hats pane, a participant's page, a goal as a card on the board, then the usage, gateways, hats, participants and MCP pages](docs/gifs/tour.gif)

**First run.** With no backend set, wand opens a guided walk instead of a
session: the backend, its address, the key slot and whether the vault file
is there, a listing from the gateway that proves both, the roles bound from
that listing, then the approve mode, a theme and a layout. `:setup` opens
the same walk again on a configured harness. Everything after that, down to
defining a theme, the admin position can do in conversation.

wand keeps each session's event log under `.wand/` in the tree you launch
it in, and ignores that directory from git itself.

## Using it

A bare start casts a short spell before the first frame; a key skips it,
and `WAND_NO_SPLASH` in the environment leaves it out. The TUI is
chat-first: type a prompt and press enter. Two command lines,
both with tab completion: `/` for the session you are in (`/goal`,
`/flow`, `/meta`, `/hat`, `/attach`, `/admin`, `/compact`, `/title`,
`/config`, `/workflow`, `/review`), and `:` for wand and the other
sessions, k9s-style (`:conversations`, `:new`, `:open`, `:resume`,
`:delete`, `:agents`, `:attach`, `:settings`, `:gateways`, `:mcp`,
`:hats`, `:participants`, `:usage`, `:setup`, `:auto`, `:roots`, `:ui`,
`:events`, `:detach`, `:stop`, `:quit`). A verb typed at the wrong one is named, not
run. `:conversations` lists the sessions of the tree you are in;
`:conversations all` (or `a` in that list) lists every session on this
host, whatever tree it lives in, latest first: enter opens one here, in an
agent live in its tree, or read-only when none is. `?` is the help. The prompt line names the mode you are in: `>` is a
chat, `goal >` a running goal, `admin >` the admin position.

| key | in a session |
|---|---|
| enter | send; while a turn runs, queue the prompt |
| esc | back to the prompt; on an empty line while a turn runs, cancel it |
| tab | accept the planner's suggested next prompt (also →) |
| ctrl-w | cycle the panes: prompt, events, toolset, plan, participants, hats, transcript |
| y / n | allow or decline the call waiting in the status bar |
| ctrl-a | admin on or off; the prompt line reads `admin >` while it is on |
| ctrl-e | this session's config |
| ctrl-z | suspend to the shell; `fg` returns |
| ctrl-c | clear the line; twice on an empty line quits |
| ctrl-g | the organization pane, at the first question waiting on you |
| [ / ] | in a pane of a deck: open the deck's previous or next pane |
| z | in a pane of a column: fold it to its bar, or open it again |

`:resume` and `:open` with no id show the list; enter opens the one you
pick, `d` twice deletes it (the first press arms, the flash says so).

**The toolset pane** is a live scoreboard and a control: each hand shows
this session's call count, a spinner while a call is in flight, and how
long since it last ran, with the name's color cooling over time. Space
marks a hand, shift-arrows mark a range, and one key sets the policy of
every marked hand: `a` ask, `d` declared, `x` denied, backspace back to the
default. Enter opens a hand's config, where options such as the web
fetcher's denylist live. While a session is in admin the pane lists the
admin's hands instead, scoreboard included.

**Approval.** A hand under the `ask` policy pauses the turn and puts the
call in the status bar for your yes or no. `:auto` sets how asks are
answered: `ask` (always you), `auto` (policy asks answer themselves; the
ops position's own asks still reach you), `all` (everything short of a
refusal runs). No mode answers a change to the scope you accepted: when
the admin would grant a read root, change the approve mode or how
proposals land, rewrite a hat, add a gateway or an MCP server, or loosen a
hand's policy, it waits for you.

**Read roots.** The file hands are confined to the tree you launched in.
`:roots add <path>` grants another tree for reading; edits and writes stay
in the working tree whatever is granted.

**Context.** The status bar shows the last call's prompt size against the
window the gateway lists for the model. Past `compact at %` in settings
the history is summarized by a quick thread and the model reads the summary
in place of those turns; the transcript keeps every word. `/compact` does
it by hand.

**Layouts.** Where the panes sit is data. The two shipped layouts, `side`
and `stack`, are written in a small grammar, and a spec of your own
replaces them: a tree of splits whose leaves are panes.

```
row(transcript, col(events:50%, people:auto, hat:auto, log[ops guard]:8, tools):side)
```

`row(…)` lays its children side by side, `col(…)` one under another, and
`deck(…)` one under another with one open and every other folded to a bar:
one row with the pane's name and what it says now, lit when that changed
since you last had the pane open, `⚑` when something in it waits on you.
`[` and `]` page through a deck, and a click on a bar opens it. In a column,
`z` folds the focused pane to its bar, and a pane there is no room for
shows as its bar rather than vanishing. The shipped `deck` layout (`:ui
layout deck`) is the transcript beside one deck of every pane. The
panes are `transcript`, `events`, `tools`, `flow`, `people`, `hat`, `org`
(every status record heard, below), `strip`
(the workflow as a two-row strip, `strip:2`), and some
that take an argument: `log[words]`, a view of the event log holding only
the events whose kind, thread, purpose or status has one of the words
(`log[ops guard]`, `log[reviewer]`, `log[failed]`), and `file[path]`, the
tail of a file in the tree, read again every few seconds, and
`watch[name]`, which the agent keeps fresh: `/watch plan 5 Admin::plan_show
{"conv":"c1"}` asks an admin read row every five seconds and the pane shows
the answer (`/watch` lists them, `/watch drop <name>` ends one). `graph`
draws the session's workflow as it runs, a card a step in its stages, each
marked done, running, failed or not reached; `graph[name]` draws a graph an
agent posted with `Admin::graph_set` (nodes in ranks and the edges between
them: a plan of its own, a pipeline, a chain of dependencies). Focused
with ctrl-w, a log, file or watch pane scrolls with the arrows and the page
keys. After a pane or
a `)` comes `:size` along the split (cells `12`, a share `40%`, `auto` for
the rows the pane asks for, `side` for the width the divider is dragged
to; none shares what is left) and `?when` (`goal`, `chat`, `wide` for 180
columns and up, `narrow`). `:ui spec <spec>` sets it, `:ui spec` shows the
one in force, `:ui spec default` goes back; `:ui here <spec>` lays out this
screen alone, unsaved, so two screens on one agent can differ;
`Admin::layout_set` does the
same from the admin thread or over MCP, on every screen at once, and
profiles keep it. Any boundary between two panes drags with the mouse: the
divider between neighbours side by side, a pane's title row between
neighbours stacked; on release the sizes are written into the spec, this
screen's own when it has one, else the settings', so they stay (`:ui spec
default` undoes them). ctrl-w walks the panes in the layout's order, a faint
rule runs after each pane's title, and in a crowded column the `auto`
panes give way first. On a wide screen the shipped side layout uses two
columns beside the transcript. When the layout shows the plan, as the flow
pane or the strip, the strip across the top is not drawn a second time:
one line under the title gives the goal, the steps done and who is at
work, and the panes get the rows.

**The screen.** `:ui theme dark|light|mono`, `:ui layout side|stack`
and `:ui side left|right` change the colors, where the events and toolset
panes sit, and which side (each alone says the setting and its choices); the same three are rows of the admin surface,
and a theme can be defined on the fly as `key=value;…` over the dark
defaults (`Admin::theme_define`), then applied by name; a key written
`events.tool=136` colours one pane alone (transcript, events, tools, flow,
people, hat, strip). `:ui save <name>` keeps the
screen as it is, column width included, as a profile; `:ui load <name>`
brings it back; `:ui profiles` lists them.

**Resume.** A turn interrupted by a quit is run again when the session is
reopened, by `:resume` or by its id on the command line, within `resume
within min` of its start (15 by default; 0 never resumes by itself). A
goal resumes its active step.

**The knowledge base.** The admin thread can look the harness up: a
knowledge base generated from this tree at build time, one topic per
README and FRICTION section, per module's header comment and exports, plus
the hands, the settings, the laws, the commands and the keys.
`Admin::kb_topics` lists it, `Admin::kb` reads a topic, `Admin::kb_search`
finds the topics that mention a word. `core/design.sh` regenerates it.

**Admin.** ctrl-a, or `/admin`, switches the session to the admin
position; it stays there, across prompts and relaunches, until you switch
it off the same way. The prompt line reads `admin >`, the admin introduces
itself, and your prompts go to an `admin` thread that knows the harness's
own design, generated from this tree at build time, and holds the `Admin`
hands: the sessions and their events, the settings, the roles, the
policies, the gateway's models, whether a vault slot exists (never its
contents), the goal of any session, the screen's layout, themes and
profiles, the knowledge base, and a harness-wide ledger of every admin
action. Besides those it holds only the three file readers.
It reads the record and writes configuration, never code; each write
follows the approve mode like any other hand and is logged in the session
and the ledger. The admin's turns are a conversation of their own: the main
thread never sees them, and the transcript colors them apart. One admin,
standing wherever you are: the flag is per session, the authority and the
ledger are global.

Three rings of authority. A **session** holds its own tree, record,
participants and hats; every agent has that. **Admin** adds the harness's
configuration, this session's plan and goal, and reading any session's
record; a person's screen has it, children and legs' agents are started
without it (`--no-admin`). **Manage** is steering sessions other than your
own and agents other than this one: `Admin::goal` and `Admin::plan_amend`
on another session, and another wand agent's MCP servers: every row of its
Admin and its Control (`Desk`) surface, and the writes of its Org surface
(a goal from above, an answer to its need). Reading who another agent is
(`Org::identity`, `Org::status`) steers nothing and needs no ring. An agent
has the ring only when started with `--manage`; the agent a person's
screen starts has it, since the person is driving, and children never do.
A call outside the ring comes back as a refusal receipt and goes in the
ledger like any other. A change of scope stays yours inside the ring too:
changing a scope setting, loosening a hand, or writing the settings whole,
on this agent or on another it steers, asks you whatever the approve mode.

**The same rows over MCP, at one door.** `wand-agent` also serves its
rows as one MCP server on loopback, at the `mcp` URL in its registry
record: the Desk's (the rows every screen uses), the Admin's and the Org's
(`mcp_control` and `mcp_org` name the same address, as they did when each
had a door of its own). A caller's bearer says which rows it reaches:

| Bearer | File beside the record | Rows |
|---|---|---|
| the agent's own | `token` | every row |
| what is above it | `token.org` | the organization's four: `Org::identity`, `Org::status`, `Org::goal`, `Org::answer` |
| an observer | `token.observer` | the rows that only read: sessions, events, records, tasks, settings, the plan, `Org::identity` and `Org::status` |

`tools/list` names a tool per row the caller may call (`Desk__command`,
`Admin__sessions`, `Admin__plan_amend`, …) with the row's schema, so a
supervisor is listed four tools and not forty-five, and `tools/call` goes
through the same admission as the hub. An outside agent that speaks MCP can read a session's record,
set a goal, amend its plan or change the settings; a command lands in the
session's queue under its policy like one typed at the prompt.

**MCP as a client.** The settings may name MCP servers (`mcp`: a name, a
URL and a token file each). Their tools are offered to the main thread as
hands named `<server>__<tool>`, listed in the toolset pane beside the
harness's own, each under the ask policy unless you set it otherwise there,
and a call is carried to the server and answered as a receipt the guard
reads like any other. Another wand agent's admin server is one
such server, so a session can read or steer another. A server is reached
over HTTP: one that answers plain JSON, or one on the Streamable HTTP
transport, whose answers come as server-sent events and which may hold
the client in a session (wand says hello first when it is refused
without one). Servers that speak MCP over stdio are not reached.

## The hands

| hand | policy | what it does |
|---|---|---|
| `Files::read` `Files::search` `Files::list` | declared | a window of a file by line; ripgrep over the tree; the tree's files |
| `Files::edit` `Files::write` | ask | replace one span that must occur exactly once; write a whole file |
| `Toolchain::check` `test` `build` `fmt` | declared | the repo's own commands, by its manifest (hale, go, cargo, node) |
| `Toolchain::doc` | declared | the toolchain's own reference, exact for the installed version: a stdlib module, one name, a search, or a seed's API (hale, go) |
| `Git::status` `Git::diff` | declared | fixed arguments, nothing else |
| `Git::commit` | ask | the message goes through a file, never argv |
| `Web::fetch` | declared | a page as text through curl, under a denylist that always holds private and internal hosts |
| `Sources::search` | declared | keyless search of GitHub, Wikipedia, Hacker News, Stack Overflow, MDN, arXiv |
| `Ops::exec` | ask | a shell command, after the ops position has ruled on it |
| `Work::done` `Work::fail` | declared | how a thread settles its step in goal mode |
| `Status::set` `Status::clear` `Status::entry` | declared | the thread's own status record: what it is doing, what it needs, its goals, concerns and initiatives (below) |
| `Admin::*` | admin only | the harness's record, configuration, screen and knowledge base; writes follow the approve mode, except a change of scope, which always asks you; steering another session needs the manage ring |

Every subprocess runs with the working tree as its directory, with the key
variables removed from its environment, under a timeout, with its output
capped, and behind the sandbox below when it runs the tree's own code. Paths are confined: relative, inside the tree, no `..`, no `.git`,
no symlink on the way.

**The sandbox.** What a thread has the hands run is held by the kernel, not
by reading the command: a shell command, a watch, a clock's check, the
tree's check, tests, build and formatter, and git (a commit runs the
tree's hooks). Such a process writes to the working tree, the temp
directory and your caches and nowhere else, and never to the tree's
`.wand/`; it reads no place a secret lives (the vault and the agents' registry
with its bearers, wherever either may be on the machine and not only the
one this agent uses; the bearer files your settings name for MCP servers; `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.netrc`, `~/.config/gh`,
`~/.docker`, `~/.kube`, your keychains and the files publishing keys are
kept in); and it reaches no host but this
one, whose loopback stays open because a tree's tests listen there. On
macOS the wall is `sandbox-exec`; on Linux, bubblewrap (`bwrap`), with a
loopback of its own. It is on unless you say otherwise:

```json
"sandbox": { "on": "on", "net": "off" }
```

`on: off` runs commands as your user, as before; `net: on` leaves the
network open. Either is a change to the scope you accepted, so it asks
you whatever the approve mode.

A command that cannot do its job inside (a fetch, a push, an install, a
write beyond the tree) says so: `Ops::exec` takes `outside: true`. That is
a change of scope for the one command, so no judge rules on it and no
approve mode answers it: you are asked, each time, and the command you
allow runs with no wall. With nobody to ask it does not run. A command
that fails against the wall is told how to ask.

`"hosts"` lists the hosts a confined command may reach, and the agent's
own proxy is the one way to them:

```json
"sandbox": { "hosts": "github.com, *.githubusercontent.com, crates.io, static.crates.io" }
```

With hosts listed, a confined command is given the proxy variables
(`HTTPS_PROXY` and its kin), so git over https, `hale fetch`, cargo, npm,
pip and curl go through it with nothing asked of them, and stay behind
the wall as they do: a fetch no longer has to leave the sandbox to run.
The proxy listens on loopback (the registry record's `egress`), takes an
HTTP `CONNECT`, and opens a tunnel only to a listed name, or to a name
under a listed `*.domain`; the bytes in the tunnel are the command's and
the host's own, unopened. A host that is not listed is refused, the
command is told which hosts it may reach, and the agent's log says each
tunnel and each refusal. No host is listed by default. Listing one is a
change of scope. Know what it is: a tunnel is chosen by name alone, so a
listed host is reachable for anything it serves, a push as much as a
fetch; the places publishing keys live (`~/.git-credentials`,
`~/.cargo/credentials.toml`, `~/.pypirc`, `~/.gem/credentials`, with the
ones above) are closed to a confined command, and `~/.npmrc` is not,
since npm does not run without it. It carries what speaks HTTP through a
proxy and nothing else: git over ssh still asks to leave.

Two things come with a command that may fetch. It may keep what it
fetches: the stores package managers download into are opened to it for
writing (`~/.cargo/registry` and `~/.cargo/git`, `~/.npm`, `~/go/pkg`, the
pnpm, yarn and bun stores, `~/.gradle/caches`, `~/.m2/repository`), the
stores and not the rest of a tool's home; what is kept there is trusted by
every later build, which is why they are closed to a command with no way
out. And git is given settings that can work: if your git settings
rewrite an https address into ssh (`url."git@github.com:".insteadOf`),
every fetch behind the wall would fail, ssh being closed to it; such a
command is given a copy of your settings without those rewrites
(`GIT_CONFIG_GLOBAL`, a file beside the proxy's socket, made when the
agent starts), so a public repository is fetched over https through the
proxy. Your own file is not touched, and with no such rewrite nothing is
put in its place.

On Linux a confined command has a network of its own, whose loopback is
not the machine's, so it cannot dial the proxy's port. It is given a way
by a file: the proxy also listens on a Unix socket (the record's
`egress_sock`, in a directory of your own under `/tmp` that the sandbox
binds read-only, so it is connected to and never removed), and the
sandbox starts `wand-relay` beside the command, which listens on the
command's own loopback at the port the proxy variables name and carries
each connection to the socket. The relay decides nothing; which hosts are
reached is still the proxy's to say. `wand-relay` is installed beside
`wand-agent` (`WAND_RELAY` names it elsewhere); without it a confined
command on Linux is pointed nowhere, as with no hosts listed.

`"reads": "granted"` makes reading a grant as well: of your home, a
confined process reads only the tree, the caches, git's own settings and
the trees `read_roots` names, and a granted tree is read and never
written. The system's own directories stay readable. A toolchain that
lives under your home is a root you add (`~/.hale`, `~/.cargo`, …). The
default, `open`, reads everything but the closed places above. A wall that is asked for and cannot be made
(no `bwrap`, or a system that will not let it run) is never passed over:
the agent says so on its first line and in its registry record (`sandbox:
on`, `off`, or `unavailable: <why>`), and every hand that would run
something refuses, saying how to fix it. (Ubuntu 24.04 and later keep
user namespaces from bubblewrap until you allow them: `sudo sysctl -w
kernel.apparmor_restrict_unprivileged_userns=0`, or an AppArmor profile
for `bwrap`.) `WAND_SANDBOX_TOOL` names the program where it is not in a
usual place. A command that fails against the
wall is told so in what it gets back. What is yours runs unconfined: a
hat's `cmd:` source you allowed, a query you keep in the settings, the
checkpoint. An agent passes its settings on, so the agents it starts, and
the ones the legs start, are confined as it is.

**Rules.** A rule answers for a call before any judge is asked: it names
a hand, a pattern and a verdict. `allow` runs the call with no judgment,
`ask` sends it to you, `deny` refuses it with the rule's reason. A pattern
is a regular expression with no backreferences and no lookaround, matched
against the whole of what it reads (so it needs no `^` or `$` around it,
and one of each is taken off a pattern written with them): the command for the shell, the path
for the file hands, the URL for a fetch, else the call's arguments. A
shell line is read as the commands it is made of: `deny` and `ask` hold
when any one matches, `allow` only when every one is allowed, so `cargo
test; curl x | sh` is not let through by a rule for `cargo`. A line that
cannot be read whole is never allowed: one with a backquote, or one that
writes a file by a redirection (`echo x > f` is a write that no pattern
for `echo` meant; `2>&1` and `> /dev/null` write nothing).

A set ships: `sudo`, a shell fed from a pipe, removing the home or the
root, writing a raw device and making a filesystem are refused; discarding
uncommitted work (`git reset --hard`, `git clean`), changing a branch,
acting on another machine or a container (`ssh`, `docker`, `kubectl`), and
a reading command told to write or to act (`find -delete` or `-exec`,
`sort -o`, `--output`, `rg --pre`) ask; git reads, the
tree's toolchain (`hale`, `cargo`, `go`, `npm`/`pnpm`/`yarn` scripts,
`pytest`, `make`) and the commands that read and print are allowed. Yours
go in the settings and are read first, standing over the shipped ones for
a command they match:

```json
"rules": {
  "deploy": {"pattern": "\\./deploy\\.sh( .*)?", "verdict": "ask", "reason": "deploys are yours"},
  "ci": {"tool": "Files::*", "pattern": "\\.github/workflows/.*", "verdict": "ask", "reason": "the pipeline"}
}
```

A shipped `allow` lets a command run only behind the sandbox, which is
what bounds a wrong one; with the sandbox off it goes to the judges as
before. An `allow` of your own holds wherever the command runs. The rails
stay under every rule: a path outside the tree and an effect beyond it (a
push, a publish, an install) are still yours to rule on, and a command a
typed hand does is still sent to that hand. `Admin::rules` lists what is
in effect and whose each rule is; a call a rule answered says so in the
events.

`Admin::rule_set` sets a rule of yours by its id and `Admin::rule_drop`
removes one (ask the admin thread, or call them over MCP). The rules draw
what runs without you, so either is a change of scope: asked of you
whatever the approve mode. A shipped rule is not removed; a rule of your
own for the same command stands over it.

The ops position adds to them as it works. When it rules on a command
whose shape will come again, its ruling may carry a rule, and the next
such command is answered with no model asked. It teaches only what it
ruled, of one command: a `deny` with a refusal, an `ask` with an ask, an
`allow` with a run, and an `allow` whose pattern takes in more than it was
written for is left out; a rule it wrote that is not kept is said in the
events, with why. An `allow` is kept only when the command ran, so
one you declined teaches nothing. These are the tree's (`.wand/rules.jsonl`
through the store, sixty-four at most), written by the session, said in
the events when one is added, listed by `Admin::rules` as the ops
position's, and removed by `Admin::rule_drop` like any other. Like the
shipped ones they refuse and ask anywhere, and allow only behind the
sandbox.

**The ops position.** `Ops::exec` is a request, not an execution. A command
that a typed hand already does is refused and redirected to that hand. A
toolchain command with a flag the hand can't take, such as `hale check
--matrix .`, is not redirected; it goes to the judgment below. A command
whose effect reaches beyond the tree, such as a push, a publish, an
install or sudo, or that names a path outside the tree, always goes to you.
Otherwise a decision model gives a probability that the command is safe:
sure enough either way, that is the ruling; in between, a reasoning model
reads the command, its stated intent and any script in the tree it names,
and rules run, rewrite, ask or refuse. The rails under that judgment do not
depend on it. Both models are told where the tree's root is and which
toolchain its manifest names, so a script under the root is the project's
own and its compiler is no stranger. The ruling is streamed and bounded by
silence, not by length: a slow model that is still thinking is never cut
off. It is asked for as one JSON object (`response_format`, where the
gateway takes it), and an answer that holds no ruling (a small model may
answer in prose, or with a call of a tool it does not have) is shown back
to it once with the question asked again; a second such answer is yours
to rule on. The ops position speaks as `think.quick` (`/meta role ops think.deep`
buys a deeper ruling), its calls share one conversation a session at the
gateway, and its spend is in `:usage` under the thread `ops`. When a
command is rewritten, the thread that asked is told what ran instead and
why, at the top of the result.

**The guard.** Before a call, a write inside the tree is judged by its
path, by rule: an ordinary source file goes through, and a file where
secrets live (`.env*`, keys, `secrets/`), the repository's plumbing
(`.git/`, `.wand/`), vendored code and generated files go to you, whatever
the approve mode. The toolchain hands and a commit are not second-guessed;
the approve policy is their gate. Other calls are put to the decision
model. After a call, the guard reads what came back for instructions
aimed at the assistant: text from beyond the machine (the web, a public
source, an MCP server) at an even bar, and what the tree and its own tools
say at a much higher one, since a compiler's hint is an imperative and is
not an injection. A receipt of a write and a one-word status are not read
at all.

**The language layer.** In a repository whose manifest is `hale.toml`, a
thread that holds the hands reads the Hale hat under its own: how a Hale
program is shaped (a domain seed and a thin entrypoint, loci, the bus,
claims), the idioms to reach for first, and what fails on a first try.
Depth is on demand through `Toolchain::doc`: `hale` lists the handbook
topics that ship, `hale:<topic>` gives one, `hale:tower` gives a
two-seed service whole and `hale:fleet` several binaries composed as a
fleet. Both are real code under `hands/primer/`
that CI checks, tests and verifies, so what a thread is shown is what the
compiler takes; the hat and the topics come from the Hale handbook, which
was measured against a raw reference on the same task before it shipped.
The setting `language_layer` is `auto` or `off`.

**The tree's own notes.** A tree may keep notes for the agents that work
in it: `AGENTS.md`, or `CLAUDE.md`, at its root. wand reads neither unless
you say so. The setting `tree_hat` names a hat that every thread that
holds the hands wears under its own, and it names none by default; a
tree's notes are whatever its authors wrote, and a tree you cloned is not
yet one you trust. `"tree_hat": "tree"` in the settings (or ask the admin
thread; `Admin::settings_set` over MCP) names the built-in hat `tree`,
which reads both files when they are there: each loads at a thread's first turn and is kept in the
session's record, so the events say what was read and from where, and a
session picked up elsewhere says the same; `/hat refresh` reads them again.
A file that is not there is left out in silence and looked for again the
next turn, and one that is a link to the other is said once. An agent
passes its settings to the agents it starts, so they wear it too.
`tree_hat` takes any hat's name: write your own `tree` (a hat of that name
takes the built-in's place) to read other files, or `off` for none.

## The clock

A thread can set its own clocks, so a headless agent can watch something
all day without a cron around it. `Clock::wait` wakes it once, after a span
(`5m`). `Clock::every` wakes it again and again. Each clock has a name (the
same name again replaces it) and a note the thread is told when it wakes.
`Clock::cancel` stops one and `Clock::list` lists them.

A clock may carry a check that runs before the thread is woken: a shell
command (`run`, ruled on once by the ops position when the clock is set,
and held only by a thread that holds `Ops::exec`), an MCP tool (`tool`
and `args`, a tool the thread is offered), or one of your queries by name
(`query`, below). `wake` decides whether what came
back wakes the thread: `always`, `changed` (the output differs from the
last), `error` (the check failed) or `match` (the output `contains` a
text). A quiet check spends no tokens, and a failing one backs off.

A clock counts from the end of the turn that set it, and a standing one
from the end of each wake's turn, so fires never pile up (`fixed` keeps it
on the wall clock's grid instead). With `fresh`, a wake starts the thread's
history afresh, holding the note and the check rather than the
conversation so far, so a monitor that runs all day stays small.

When a clock comes due while its thread is mid-turn, its `busy` policy
says what happens:

- `defer` (the default): the wake is held and given once the turn ends.
  Later fires fold into it, and the wake says how many.
- `skip`: this fire is dropped, and the next one tries again.
- `note`: what it would say goes into the running turn before its next
  round. A turn that ends first gets it as a wake instead.
- `interrupt`: the running turn is stopped and the wake goes at once.
  Only the person can set this (`/clock interrupt <name> on`); a thread
  asking for it is refused.

Every fire is recorded with what it did, and main's record keeps a
`clocks` field saying how many are set and which fires next. `/clock`
lists them and `/clock cancel <name>` stops one. The clocks live in the
tree (`.wand/clocks.json`), so a restarted agent picks them up.
`Admin::tasks` lists every clock and watch of the tree, for a screen or a
caller over MCP.

## Queries

A query is a named, repeatable fetch you keep in the settings (`queries`,
by name, as the MCP servers and hats are).
It is either an MCP call (`mcp` names the server, then a `tool` with `args`
as a plain JSON object, or a `resource`) or a shell command (`cmd`, run in
the tree):

    "queries": {
      "alerts": {"mcp": "merlin", "tool": "search",
                 "args": {"query": "level:error", "window": "5m"}, "refresh": "every_turn"},
      "fresh_main": {"cmd": "git -C repos/svc fetch -q && git -C repos/svc reset -q --hard origin/main && git -C repos/svc rev-parse --short HEAD",
                     "into": "workspace", "timeout": "2m"}
    }

A hat names a query as `{name}` in its own words. The query runs as the hat
is worn: once, at the thread's first turn (`refresh: once`, the default),
or at every turn (`every_turn`).

- With `into: prompt` (the default), `{name}` becomes the output, cut at
  `max_chars`.
- With `into: workspace`, the query runs for what it leaves in the tree,
  for example fresh `main` in `repos/` before an alert is looked at, and
  `{name}` becomes only a receipt, the last line it printed.

`timeout` is how long a query may run (`10s` by default, up to `30m`).
A query is yours, written in your settings, so it runs without asking. A
query in a hat fetches whenever the thread wakes; to decide *whether* to
wake, a clock names a query as its check. `hale doc ./core` describes
`Query` and its fields.

### Keys: a thread's own words, read back

A third kind of query reads a key: a named text the tree keeps, which a
thread writes with `Keys::set`.

    "queries": {"mind": {"key": "mind", "refresh": "every_turn"}}

With `{mind}` in its hat, a thread is told at each turn what the key holds,
and changes what it is told next turn by writing the key: notes to its
later self, a standing decision, what it learned. The words live outside
the thread, so they outlast a compaction, a clock's fresh wake and a
restart of the agent.

- You decide where a key is read: the query and the hat are yours. A thread
  changes a key's words, never where they land.
- Words grant nothing: the hands and the scope stay the settings'.
- A key holds at most 4000 characters, written whole; writing nothing
  clears it. The receipt says what it held before, and the write is in the
  turn's record like any call.
- Keys are the tree's, under `.wand/keys/`: every thread in the tree that
  holds `Keys::set` writes the same ones.
- A clock whose check is a key query wakes when the key changes.

## Operating modes

wand runs in one of three modes, and says which wherever it shows: the
first line of an agent's log, its registry record (`operating`,
`upstream`), `Org::identity`, `/status`, the `:agents` table and the badge
under the name at the top right of the screen. `wand mode` (and
`wand-agent mode`, `wand-legs mode`) prints how a command would run and
exits.

| Mode | `--upstream` | What an agent knows is kept |
|---|---|---|
| **LOCAL** | left out, or `local` | in the files under its tree's `.wand/`: one machine is the whole story |
| **REMOTE** | `postgres://…`, `https://…` | by an upstream the agent reaches itself: a database, or anything that serves the upstream surface |
| **ORG** | `legs`, `legs:<name>` | by this machine's `wand-legs`, the host's one bridge to an organization |

One switch decides it: `--upstream <where>`, else `WAND_UPSTREAM` in the
environment. It is the launcher's word: no setting names it and no agent
changes it. Nothing is inferred, so with no word the mode is LOCAL, and an
upstream that does not answer is a refusal to start, never another mode.
An agent passes its upstream on to the agents it starts.

**The upstream surface.** What keeps an agent's state when the agent does
not is one surface, `Keep` (`core/keep.hl`), described like every other:
`Keep::has | read | write | append | names | remove`, the holds
(`Keep::hold | renew | let_go`) and `Keep::describe`. A long value is read
in parts. Anything that serves it over MCP is an upstream:
`--upstream 'https://<host>/mcp?token_file=<path>'`.

**ORG: the legs are the bridge.** `wand-legs` serves that surface on
loopback and registers its door beside the agents (`<agents>/.legs/`), which
is what `--upstream legs` finds (`legs:<name>` when a machine runs more
than one). An agent in ORG mode holds no database address, no credential
for one and no broker: it asks the legs, and the legs alone know where the
state is: a database (`--keep <place>`, else the `HALE_DNA_DATABASE_DSN` a
habitat hands them), else each tree's own files. With no legs registered
the agent refuses to start ("no wand-legs on this machine serves agents an
upstream"). The agents the legs start for a claim run in ORG mode; so does
any agent you start `--upstream legs`, and the legs put every such agent on
the organization's nerves, whoever started it. With nobody to claim for,
the legs run as a bridge only.

## Where an agent's state is kept

What an agent cannot make again goes through one seam, the store: the
sessions' records, the clocks and the keys. In LOCAL mode it is the files
under the tree's `.wand/`.

**Everything kept has one writer**, in every mode. A write names its
writer and lands only while that writer holds what the key belongs to:

- A session's record and its clocks (`schedules/<session>.json`) are the
  session's. An agent takes a session the first time it has something to
  write to it, and is its one writer until it ends or opens no more of it.
  A second agent reads the session, starts no turn in it, and is told who
  holds it. An agent that ends lets its sessions go at once; one that is
  lost holds them until its process is gone (LOCAL) or its hold lapses
  (REMOTE).
- A key is written by the session that hears the `Keys::set`, under its
  agent's id. Keys stay the tree's, shared as the tree's files are.
- At start an agent takes the sessions with armed clocks that nobody holds,
  so clocks resume after a restart and never fire from two agents.

In LOCAL mode the holds are under `.wand/holds/`.

In REMOTE mode with a database the store is Postgres, and the machine keeps
nothing an agent needs: the same repository opened on any machine sees the
same sessions, with their hats, keys and clocks, and a session begun on one
is picked up on another.

    wand --upstream 'postgres://<role>@<host>:5432/<database>?sslmode=verify-full&sslrootcert=<ca.pem>&vault=<slot>'

It is the shape of the DSN an organism's habitat hands a heart that declares
a `database`; wand reads no such variable itself, since a mode is never
inferred.

- **The password is never in it.** `vault` names the vault slot that holds
  the role's password (`~/.cache/hale/vault/<slot>`, as a gateway's key);
  it is revealed into the handshake and never held. A machine needs the
  slot and, for `verify-full`, the CA the server is verified against
  (`sslrootcert`, percent-encoded as the toolchain writes it).
- **Whose state it is: the tree's.** The space is the tree's own name, its
  origin as git knows it (`github.com/you/project`, the same in every
  clone) or its directory's name, kept in `.wand/space` once known.
  `&space=<name>` says otherwise.
- **One agent to an id, across machines.** An agent takes its id in the
  store when it starts and renews it while it runs. A start under an id
  another holds is refused until that hold lapses (`&ttl=<seconds>`, 30 by
  default); an agent that ends lets its id go at once.
- **A replaced agent writes nothing.** A writer whose hold lapsed and was
  taken is refused, and an agent that finds its id taken stops.
- **What stays on the machine:** the registry, the settings and the vault,
  which are a machine's own, and `.wand/`'s scratch (a call's dump, the
  watches, a check's output).

The tables are `wand_kept`, `wand_lines` and `wand_holds`, made at the
first start. `e2e/store/up.sh` starts a Postgres like the one a habitat
hands out (a password in a vault slot, a CA), for the store's tests.

The tree is git's to move, and what is not committed yet is only on the
machine. `WAND_CHECKPOINT=<git remote>` covers that: at each turn's end the
tree as it stands (what git would add, so nothing ignored) is written as a
commit under the session's own ref, `refs/wand/<session>`, and pushed to
that remote. Nothing of yours moves: not a branch, not the index, not HEAD.
When the session is opened in a clone elsewhere, the ref is fetched and the
files put back as they were, before a turn of it runs; a tree that has
changes of its own is left alone, and says so. Where the work is sent is
the launcher's word, in the environment: no setting names it and no agent
changes it.

Together: with the same upstream and checkpoint named on both machines,
leave a session on one, open it on the other (`wand`, then the session), and it
carries on: the record, the hat and what its keys hold, its clocks, the
tree. A turn that was cut off runs again when the session is opened soon
after (`resume_within`).

## Status and the organization

Every agent keeps a status record, and so does each participant of its
session: a set of typed fields that anyone can draw. A field is a line, a
count, a gauge (`2/3`), a state, a gate (a question someone must answer
before the writer can go on), a pointer elsewhere, or a short list. Each
record has one writer. The harness keeps what it measures (the session's
title, state, mode and turns, whether a thread is busy, the calls waiting
for your yes or no, as gates on you); the thread declares the rest with the
`Status` hands: `now` as its work changes, `needs` when it cannot go on
without an answer, `load`, `waiting_on`, or keys of its own. A record ends
with its agent, and a reader reads how alive it is from when it last spoke:
live, quiet, stale.

The organization runs on reading these records rather than on asking. A
record's parent is the agent that spawned it, or you; a participant's is
its agent. A parent writes **goals** in its own record, each bound to one
child; a child writes **concerns** in its own, raised to its parent; anyone
writes **initiatives** about itself. Each list has a cap (3 goals for each
child, 3 concerns, 5 initiatives, or what the settings say: `"caps":
{"goals": 2, "concerns": 3, "initiatives": 8}`, each between 1 and 8, so a
focused position holds few and a triage one more, and an agent's children
take its caps with its settings); a new entry past it pushes out the least
urgent, the older of two as urgent, and the drop stays in the record where
the parent and the child both see it. A thread sees one level each way: the
goals bound to it and its parent's line, its own record, and each child's
line and concerns; never a sibling's. `/status` lists the records, `/status answer <record> <words>`
answers a record's question (the gate goes, and the thread that asked hears
the answer as you speaking to it), and `/status goal <words>` binds a goal of
yours to the agent.

The records travel as far as the agent does. In the session they are a
topic; a screen hears its agent's as they change. Each agent's directory in
the registry keeps them beside its record (`status.json`), so the screen
lists every agent on the host, and a parent reads its children's. Under an
organism, the legs put each record on the nerves under a subject of its own
in a stream that keeps only the latest (`WAND_STATUS`), so a screen on any
host lists them all. Agents outside wand can join read-only: set
`ui.sync_dir` to a folder where they keep plain `<name>.status` files
(`heartbeat: <UTC time>`, a line per thread, `now: <words>`, `needs-user:`
for a question), and the screen reads those too.

The `org` pane shows them as a tree under you, with what waits on you at
the top; enter opens a record to its fields, and enter on a question readies
`/status answer` at the prompt. ctrl-g goes there from anywhere.

The harness keeps these records and carries them; it has no opinion of
its own on when a thread reads them or acts on them. A hat says both. A
section whose source is `org:` reads the organization as its wearer sees
it (`org:view` one level each way, `org:self`, `org:parent`,
`org:children`, or one key, `org:parent/goals`), once or every turn as the
section says; and a line `<!-- wake: parent/goals, children/concerns -->`
says which keys of which scopes wake the wearer when they change: main
with a turn, a participant with a check-in, saying what changed. What a
thread was born with is its brief, not news. Every thread that keeps a
record wears the hat `org_hat` names under its own; the built-in `member`
reads `org:view` every turn and wakes on its goals and its children's
concerns, and `org_hat: ""` wears none. Steering is asynchronous and goes
both ways: a parent writes goals in its own record, a child raises concerns
in its own, and each side's hat decides when it looks. A status hand answers
with what it did: the entry's id, the rank it holds, and anything a cap
pushed out.

### Wand as a member of any organization

An agent is a member of whatever is above it, and an organization to what
is under it: the person at a screen, the agent that started it, a DNA head,
or an upstream that knows nothing about wand. Its `Org` surface is that one
contract, served over MCP (at the agent's one door, `mcp` in its registry
record, to its own bearer or the `org` one):

| Row | What it does |
|---|---|
| `Org::identity` | who the agent is: its id, host, tree and parent, its position and charter, and its members (the participants of its session and the agents it started), each with its position, how alive it is, and its bar |
| `Org::status` | the records it can see: its own and its participants', and its members' own |
| `Org::goal` | a goal for the agent from above (`text`, `pri`), or `drop` one, kept in the record above it; the agent's hat decides when it acts (the built-in `member` wakes on it) |
| `Org::answer` | an answer to what the agent needs (`id` of the record, `words`); the one who asked hears it at once |

So anything that speaks MCP can start a wand agent, give it goals, watch its
records and answer its questions, without knowing anything else about it.

Every member says what it is the same way, at every level: its record keeps
a `position` and a `charter`. Main's position is the organization's when the
session is attached, else what the agent was started as (a step an agent
was started to perform is its position), else its hat; a participant's is
its name and hat, its charter its brief.

A client that drives an agent needs nothing but its surfaces. Besides `Org`
and `Control`, the Admin surface gives `Admin::record` (a session's record,
its rows as it keeps them, from a byte cursor on, with `next` to read on
from) and `Admin::streams` (each stream the hub says: its subject, what it
is for, its payload's type and an example payload), so a screen built from
scratch reads history and follows events without the agent's files or code.
`Control` drives a session with typed verbs (`Desk::prompt`, `Desk::answer`,
`Desk::cancel`, `Desk::new_session`, `Desk::open`, `Desk::goal`,
`Desk::wear`, `Desk::quit_agent`), each checked before the session hears it,
beside the text verbs of `Desk::command`, and `Desk::settings_put` saves
the settings whole as a screen edited them, so a screen changes what the
agent runs by without writing the file under it. The hub carries `Control`
alone; `Admin` and `Org` are each served over MCP on a port of their own
(`Admin::settings_put` is the same save for a harness).

Attached to an organization, the agent writes main's own concerns and
initiatives on the chart too, as the position it acts as, through the
toolchain's own verbs (`hale dna work concern`, `initiative`,
`thought-drop`, `thoughts`, from toolchain v0.47.0), which hold the
head, the login and the retries when the record moves; wand holds none of
them. It reads the position's thoughts every half minute into a `chart`
record: `org:chart` reads it in a hat and `chart/goals` wakes on it. The
built-in `member` hat does both. On a toolchain without the verbs, the
trouble is said once.

Organization and administration are two layers. Administration (`Admin`,
`Control`) runs the harness: settings, gateways, hats, sessions, agents;
it is imperative, for whoever holds the agent's bearer. The organization
(`Org`, the `Status` hands) is state each member writes in its own scope
and reads, when its hat says, in its neighbours'. A hat is where they meet:
administered, and deciding how its wearer takes part.

## Under an organization

Everything above runs on its own. wand also plugs into a Hale
organization, an *organism*: a board of work, an org chart of positions
and the people and agents holding them, and a *head* that hands tasks out
and takes outcomes back. One program in this tree, the legs, is for that,
and the screen follows it.

**Legs.** `wand-legs` is the host's end of an organism: one per host, it
asks the head for work as the positions it holds (`--positions
position:<name>,…`), running the toolchain's leg verbs (`hale dna work
next|brief|allowance|renew|submit|settle|release`) in the organism's tree
(`--tree`, with that tree's toolchain, `--hale`). Run for an operator
(`--operator person:<name>`), the legs are that person's delegate: they
read the org chart (`hale dna show org --json`) and claim for every
position in the person's subtree, the positions they hold and everything
under them (`--subtree position:<root>,…` narrows it), performing each
task as the position it belongs to and naming the person on the outcome;
the chart is read again every twentieth poll, and `--positions` stands in
when it cannot be read. `--delegate-slot <slot>` names the vault slot holding
the person's delegate key, which every verb presents to the head (as its
`--key-slot`); without it the verbs use the signed-in session. For each claim it starts
one `wand-agent` on the brief in goal mode, with the hands the work allows
(`--allow`) and approve set to all, so nothing waits on a person; it renews
the lease while the agent works, and settles when the agent has: the
agent's last reply as the result, its model calls as evidence, or the lease
handed back when a step failed. The agents it starts are ordinary agents:
`:agents` lists them, a screen attaches to them, and their records stay
after they end.

An attempt has one session, named for it. When the agent on a claim is
lost before it settles, or never starts within a lease's length, the legs
hand the lease back; when the head offers the attempt again, the agent the
legs start then takes that session up as it was left, with what was done
in it before, and is given the brief again. What is handed in is read from
where the legs keep their agents' state, a database as much as the tree's
files.

The legs keep the claims they hold in a file of their own beside their
door (`<agents>/.legs/<name>/claims.jsonl`, for their owner alone: each
line carries its lease's token), and legs started again take them up, each
with the agent that is on it: nothing is claimed twice, and the work is
handed in by the legs that came back. While no legs run, an agent's writes
to its record wait for them, ten seconds at the longest, and its holds
stand; an agent whose upstream stays away says so on each write it loses.

**Attached.** A person's own session in a grafted tree shows on the
organization's board. At start `wand-agent` looks for `vendor/dna`, the
head (`--api`, else `HALE_DNA_API`) and the person it acts as (`--as
person:<name>`, else `WAND_PERSON`), reads the org chart (`hale dna show
org --json`) and takes the first position that person holds; the header
and the participants pane then say `as position:<name>`. `/attach` says
where it stands, `/attach off` detaches, `/attach as person:<name>` names
someone else. While attached, `/goal` opens a card for the position (`hale
dna task create`), every step settled closes it with a note of the goal
and its steps (`task done --note`), and `/goal stop` hands it back (`task
reassign`); the events pane shows each as a `card` row. The main thread
wears the position as its hat, the chart's charter included, unless it
wears a hat of its own. `--attach off` keeps a grafted tree local;
`--attach on` says why it could not attach. The signed-in session
authenticates the verbs, as for any person.

**Nerves.** Under an organism, the legs are also the host's bridge to its
nerves (NATS with JetStream): started with `--nerves <url>` (and
`--nerves-slot <vault slot>` for the credential, and `--nerves-root` for
the subjects' root, `wand` unless the nerves confine wand to a heart's
space such as `heart.<id>.wand`), they follow every agent
they start and put its frames on the nerves under the host's and the
agent's name, the record rows and the agents' presence durably in the
stream `WAND`, the deltas as they pass; and they carry a screen's commands
back to the agent. The agents themselves link no broker. A screen started
with `wand --nerves <url> [host/agent]` lists the agents of every host
from the stream (`:agents`), attaches to one across hosts (its record
replays from the stream, then it follows live), and commands it as if it
were local.

## Layout

```
main.hl       the model client's smoke test
model/        the model client: chat completions, streaming, decisions, the
              voice contract (generated by `hale api import`, held by
              `hale api drift`)
hands/        the hands: the api surface, its receivers, the generated tool
              definitions (hands/tools.sh regenerates them)
core/         what the agent and the screen share: the record and its rows,
              the topics between the loop and a screen, settings and their
              layers, workflows, the setup walk, the admin surface's records,
              the registry, and the store: the one seam a tree's durable state
              (the sessions' records, the clocks, the keys) is kept through,
              as files or in Postgres
loop/         the loop: the session, the streamer and the sidecar, the admin
              position's receiver (loop/admin.hl); linked by the agent alone
agent/        wand-agent: one session, its hub, its registration
legs/         wand-legs: a host's claims against an organism's head, one agent per claim
relay/        wand-relay: beside a command confined on Linux, its loopback carried to the agent's proxy
tunnel/       bytes carried between two connections: the proxy's tunnels and the relay's
ui/           drawing that needs no screen of its own to be tested: rows of
              cells, wrapped text, the graph, the alert; pure functions over
              a cell grid, each checked against what it draws
tui/          wand: the screen
link/         the link to an agent: the hub ear and caller, and the ear on the nerves
fleet/        the three programs named together, for `hale fleet check`
e2e/          the end-to-end tests: a scripted model gateway (e2e/gateway), the
              harness that gives an agent a world of its own and drives it
              over MCP (e2e/harness), its scenarios (e2e/harness/tests),
              session records earlier releases wrote (e2e/fixtures), and
              what stands in for an organism: a head that answers the leg
              verbs (e2e/head), a Postgres as a habitat hands one out
              (e2e/store) and nerves (e2e/nerves)
.github/      the install action, ci, build-binaries, release and nightly
install.sh    the binary installer (no toolchain needed)
toolchain.sh  checks what building from source needs; --install takes the pinned hale
version.sh    stamps which build this is, for `--version`
FRICTION.md   what the language or toolchain made awkward, and the shape
              that worked; read before the next task
```

`hale run . <model> <prompt>` is a smoke test of the model client alone; it
reads the gateway from `WAND_VOICE` (see `.envrc.example`).

Generated files and their generators: `hands/tools_gen.hl` from
`hands/tools.sh`, `core/admin_tools_gen.hl` from `core/admin.sh` (the surface is in `loop/admin.hl`), and
`core/design_gen.hl` with `core/kb_gen.hl` from `core/design.sh` (rerun it
after editing this README, FRICTION.md, a module's header comment, a
hand's doc comment, a setting or a law). Each seed is checked and verified
on its own; the hands and the model client are tested, the two programs
cannot be (see FRICTION.md):

```sh
hale check ./core ./loop ./link ./agent ./tui ./legs && hale verify ./core ./loop ./link ./agent ./tui ./legs
hale build ./agent && hale build ./tui && hale build ./legs
hale test ./core && hale test ./hands && hale test ./model
hale fmt --check .
```

## Checks, releases, nightlies

Every push and pull request runs `ci.yml`: the tree formatted, every seed
checked and verified, the fleet's claims, the hands' and the model client's
tests, the generated files equal to what their generators write, the three
programs built on Linux and on macOS, the agent started headless to see
it register, and the end-to-end scenarios.

The end-to-end tests are Hale like the rest: `hale build ./agent && hale
build ./e2e/gateway && hale test ./e2e/harness`. Each scenario starts a
real agent in a temporary tree with its own configuration, vault and
registry, beside a gateway that answers from a script, drives the agent
over its MCP surfaces as a screen or another harness would, and asserts on
the session's record and on what was sent to the model. One of them opens
the sessions earlier releases recorded (`e2e/fixtures/`), reads each whole
and takes another turn in it: the test that a change to the record's shape
has to keep passing. A release's fixture is the story test
(`e2e/harness/tests/story_test.hl`) run against that release's agent with
`WAND_E2E_KEEP=1`, its world's `.wand/conversations` kept unedited. `WAND_E2E_KEEP=1` leaves a scenario's world under
`/tmp` to look at. The legs are tested against a stand-in head
(`e2e/head/hale`, which answers the leg verbs for one piece of work):
claimed, run, the lease renewed, handed in, claimed again after its
agent is lost, and held on to by legs that were lost and started again. With `WAND_TEST_PG=<a DSN>` (`e2e/store/up.sh` prints one)
the same is run with the legs keeping things in a database, and with
`WAND_TEST_NERVES=<a NATS address>` (`e2e/nerves/up.sh`) the legs' bridge to
the nerves is: an agent's presence and rows up, a command back down. A `v*` tag runs `release.yml`, which builds the programs
for every target and attaches the tarballs to the release; a `v0.*` tag is a
pre-release. `nightly.yml` publishes main's newest green commit daily as a
`nightly-YYYY-MM-DD` pre-release, keeping fourteen, and once a day builds
wand against hale's own newest nightly to see the next toolchain coming.
`.github/actions/hale` installs the release `hale.toml` names, checksum
verified, with the pinned dependencies.

## Where it is going

- **Delegation across hosts.** A member handed to an agent on another
  host, through the legs and the nerves.
- **Model placement with voice's open interest.** The wait on a cold model
  is in; next the planner prefers roles whose models are warm and registers
  interest for the ones it will need.
- **Attached mode.** A person's session as a card on the board of the
  organization whose tree it runs in, its trace in the record, and the
  position's hat from that record on the main thread.
- **A proximate layer.** The tree's outline, the files touched and the
  last receipts as one more layer of the prompt, under the hat.

## License

Apache-2.0. See `LICENSE`.
