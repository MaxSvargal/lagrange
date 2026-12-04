## Why

The owner asked on 2026-11-21 for an orchestrator that works in tandem
with its operator:

> This agent should be able to briefly explain its capabilities, how to
> interact with it, the boundaries and responsibilities, and the tools
> and features available to the operator. From the outset, the
> orchestrator should introduce itself, automatically connect to the
> relevant servers (based on project configuration), show the current
> project status, metrics, and other key data, and proactively suggest
> potential actions - including inviting the addition of new tasks or
> suggesting to finish existing work or resolve questions waiting for a
> human (from specs and memory).

and, the same day:

> Remember that the orchestrator tries not to stop working, supporting
> Lagrange loops, platform and products, and receives commands from the
> operator including new tasks. But it tries to be mostly autonomous and
> automated, and its own experience it writes to specs as proposals to
> both platform and products and writes lessons and conclusions to
> memory. It tries to automate itself, to delegate its own repeated work
> to the steward or to platform automation.

`connect-the-orchestrator-to-its-loop-hosts` (approved, no task done)
covers hosts, the install, remote-first placement and the question
batch. A review of it against these words on 2026-11-21 found:

- **Two approved changes contradict each other.** `coding-loop/FR-199`
  (`hand-the-orchestrator-to-a-fresh-session`, three tasks left) makes
  `brief --orchestrator` the only state read at a session's start, and
  its scenario S2 forbids separate `status`, `results`, `roadmap` and
  `metrics` reads. `coding-loop/FR-407` and `coding-loop/FR-408` open the
  session from a new `dashboard` command built from those reads.
  Whichever lands second breaks the other's test.
- **A host address is committed.** `./.gatehouse.exs:230` holds the
  hand-back host as a user and an IP address, while `coding-loop/FR-404`
  keeps addresses out of repository files and migrates nothing.
- **Every opening is the full tour.** FR-408 renders eight parts in
  every session, with the questions last. A returning operator reads
  about 50 lines before what waits on them.
- **No opening without a host.** FR-408 covers only a session with a
  reachable host; lane mode and a local-only product get none.
- **Nothing tells the operator how to talk to it**, and nothing invites
  new work or names the unfinished work worth finishing: 37 changes are
  `in-progress` and 344 `approved` on 2026-11-21.
- **Open questions in specs have no answered state.** 81 designs hold
  174 bullets under `## Open Questions`; nothing marks one answered, so
  an orchestrator that reads them asks settled questions again.
- **"Memory" is ambiguous.** `coding-loop/FR-231` keeps a person's
  preferences in harness memory and project facts in the store. The
  owner's "lessons and conclusions to memory" can only mean the shared
  lesson journal (`openspec/lessons.tsv`, `mix lagrange.lessons`) and
  the ledger's decisions; harness memory is per person, per harness, and
  absent in Codex and Cursor.
- **Nothing turns the orchestrator's own repetition into automation.**
  The steward acts by a policy file (`coding-loop/FR-365`) and the
  platform answers repeated asks by rule (`coding-loop/FR-364`), but no
  rule notices that the orchestrator made the same decision for the
  third time and proposes handing it over.

## What Changes

- **The opening is part of the brief** (`coding-loop/FR-693`,
  supersedes FR-407). `brief --orchestrator --opening` prints the brief
  and, after its hashed body, an `opening:` block: hosts and what each
  can do, metrics against the previous week with missed targets,
  observations, proposals, open questions and unfinished work, each with
  its source and time. No `dashboard` command is added.
- **The opening fits the operator** (`coding-loop/FR-694`, supersedes
  FR-408). An operator's first session gets the introduction: role,
  boundaries, how to talk to it, what it can do per host. A returning
  operator gets one identity line, what changed since their last act,
  what waits on them and what next, with details on request.
- **An opening without a host** (`coding-loop/FR-695`): the same shape
  from local sources, saying it runs local only and how to add a host.
- **The operator card** (`coding-loop/FR-696`): `references/operator.md`
  lists what the operator can say, the commands only a person runs, the
  roles and what the orchestrator never does, checked against the loop's
  tool list.
- **Every opening and report ends with what next** (`coding-loop/FR-697`):
  add (an invitation to describe new work), finish (the top three
  unfinished changes in roadmap order), decide (the question batch of
  `coding-loop/FR-416`).
- **Operator messages are commands** (`coding-loop/FR-698`). Each is an
  answer, a steering command, new work or a question. New work becomes a
  `status: draft` change in the repository it belongs to, a product's
  platform need going through an intake branch.
- **Open questions are read from specs and answered once**
  (`coding-loop/FR-699`). An answer is a ledger `decision` keyed by the
  change and the question; a question with one is not asked again.
  Harness memory is read only for its own person and moved to a shared
  record only on their yes.
- **The cycle never idles while work exists** (`coding-loop/FR-700`)
  across every repository the orchestrator drives: the platform's loops
  and intake branches, or its product's loops.
- **Experience becomes records** (`coding-loop/FR-701`): a correction, a
  repeated failure or a finding becomes a lesson row and, when it needs a
  change, a draft in the repository where it happened. Nothing stays only
  in chat or in harness memory.
- **Repeated work is delegated** (`coding-loop/FR-702`). `ledger
  repeats` counts the orchestrator's decisions by shape; a shape reached
  three times in 14 days becomes a draft that moves it to the steward's
  policy or to a platform rule, never one on the steward's fixed list.
- **Host addresses leave committed settings** (`coding-loop/FR-703`):
  `handback: [host:]` names a host of the `hosts` file, and a check
  refuses a `user@address` in `.gatehouse.exs`.
- **The first message costs no wait** (`coding-loop/FR-704`). In an
  orchestrator session only, the SessionStart hook prepares the opening
  in the background; the skill uses it when its state hash matches.
  Claude Code gets an agent definition that starts as the orchestrator;
  the skill stays the one source for every harness.
- **The approved changes are amended once** this draft is approved: an
  `## Amendment` in `connect-the-orchestrator-to-its-loop-hosts` drops
  FR-407, FR-408 and the tasks that build them, and names this change in
  its `depends_on`.

## Non-Goals

- A web dashboard, or a status line. The status line waits for the
  prepared opening of FR-704 and is a later change.
- Ranking work by a new score. Finish takes the roadmap's order.
- Writing harness memory from the loop, or reading another person's.
- Widening the steward's fixed list (`coding-loop/FR-368`) or letting the
  orchestrator approve a draft it wrote.
- Several orchestrators for one repository; `split-the-platform-and-product-orchestrators`
  owns which kind drives what.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: twelve requirements are added, `coding-loop/FR-693` to
  `coding-loop/FR-704`; FR-407 and FR-408 of the approved change
  `connect-the-orchestrator-to-its-loop-hosts` are superseded by FR-693
  and FR-694 through its amendment.

## Impact

- `lagrange_loop`: `brief --orchestrator --opening`, `ledger repeats`,
  the `handback` host lookup, and their MCP tools.
- `gatehouse_openspec`: the orchestrator skill (`SKILL.md`,
  `references/operator.md`, `references/tools.md`,
  `references/playbooks.md`), the plugin's agent definition, the
  SessionStart hook, and the settings check of FR-703.
- `lagrange_gen`: `mix lagrange.lessons add` is called with source
  `agent-correction`; no change to the task.
- `.gatehouse.exs`: `handback: [host:]` becomes a host name.

## Consumers

- RESHER: `.mcp.json` holds a hand-written `lagrange-loop` entry and its
  operator reads six commands to learn the state.
  Cost: one `--opening` flag on an existing command, one read-only
  `ledger repeats` command, one agent file.
  Escape hatch: `brief --orchestrator` without the flag prints what it
  prints today; a product without hosts gets the local opening.
- Axonn and Reelsberry operators, through the same install.
  Cost: the first session's introduction, once per operator.
  Escape hatch: "show the full picture" or `--opening` on demand; the
  agent definition is optional, the skill still triggers by phrase.

## Metric

- Time from the operator's first message to the opening: at most 30 s
  with the prepared opening and one reachable host (`MEASURED` at task
  6.3), against the 120 s of the approved change.
- Lines before the first item that waits on a returning operator: at
  most 5.
- Settled questions asked again: zero in the live eval.
- Orchestrator decisions of one shape made more than three times in 14
  days without a delegation draft: zero.

## Evidence

- `./.gatehouse.exs:230`: `handback: [host: "dev1@130.17.17.61", ...]`.
- `openspec/changes/archive/2026-11-23-hand-the-orchestrator-to-a-fresh-session/specs/coding-loop/spec.md:292`:
  FR-199, the start is `brief --orchestrator` alone.
- `openspec/changes/connect-the-orchestrator-to-its-loop-hosts/specs/coding-loop/spec.md:95`:
  FR-407, the `dashboard` command.
- `openspec/changes/keep-orchestration-state-in-one-store/proposal.md:1`:
  FR-231, memory keeps only a person's preferences.
- Counts of 2026-11-21 from `openspec/changes/*/.openspec.yaml` and
  `design.md`: 344 approved, 37 in-progress, 22 draft; 81 designs with
  174 open-question bullets.
