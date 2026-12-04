## Why

The orchestrator's and the loop's state lives in five places that nobody
chose between, and each has its own shape and reader:

- specs, changes and `tasks.md` in git;
- run events in the loop (`record-agent-work-in-one-event-shape`);
- the orchestrator's queue and decision log as files outside any
  repository, in `~/.claude/orchestrator`: `decisions.tsv` (rows of date,
  session, repo, what, why, evidence, undo) and `merge-queue.md`, a
  Markdown file that mixes a queue, debts seen and notes;
- the person's Claude memory files;
- lessons in `openspec/lessons.tsv` (`learn-from-each-incident`).

A fresh session therefore starts by reading files in four formats, and
learns what the last one decided only if the last one wrote it where this
one looks. This is the cost that `hand-the-orchestrator-to-a-fresh-session`
was drafted to remove for the picture of the moment: lanes, merges,
waiting items, plans and decisions. It did not classify the rest, did not
say what a decision must carry (evidence and a way back), and left the
existing files where they are. This change finishes the classification and
migrates what exists.

## What Changes

- **State is classified by lifetime and reader** (`coding-loop/FR-228`).
  One table in the loop package names four classes, each with one home
  and one schema: project truth (git), run and orchestrator state (the
  loop store), person preferences (memory), and views (rendered files).
  A command prints the table and checks that every named writer has a
  class.
- **A decision carries its evidence and its undo** (`coding-loop/FR-229`).
  The `decision` entry of the orchestrator ledger gets a schema for its
  data: what, why, evidence references and an undo, and a decision that
  reverses an earlier one names it.
- **Files are views, rendered from the store** (`coding-loop/FR-230`).
  `decisions.tsv` and the queue of `merge-queue.md` become output of one
  command, with a header that says so; a hand edit is detected and never
  read back. The next session's starting brief stays
  `brief --orchestrator` of `hand-the-orchestrator-to-a-fresh-session`.
- **Memory keeps only a person's preferences** (`coding-loop/FR-231`). A
  command lists the memory files that hold project facts and names the
  home each belongs in; it moves nothing without a yes.
- **The existing decisions are imported once** (`coding-loop/FR-232`).
  Every row of `decisions.tsv` becomes a `decision` entry, once, with the
  source file left alone.

## Amendment 2026-11-18 (rules and gates review)

Added, closing rules review F15 (change C12):

- Two kinds of operating state still live in personal files the loop
  cannot read: standing permissions (a person's Markdown file under the
  home directory) and the orchestrator's holds register with its lift
  conditions (`lagrange-orchestrator/references/holds.md:6-9` says to keep
  it "outside the repository"). The loop already keeps its own holds with
  a lift text in `Lagrange.Loop.Store.Hold`, so the watch reads one kind
  of hold and not the other.
- **A standing permission is a declared rule** (`coding-loop/FR-546`).
  It is an entry of `loop: [standing:]` in the repository config with an
  id, what it grants, an owner and an expiry date. Each entry is a rule
  of the registry of `declare-every-rule-in-one-registry`, so
  `mix gatehouse.rules` lists it with its owner and end. An entry without
  owner or expiry is refused when the config loads; an expired one
  grants nothing and the watch raises it once.
- **Orchestrator holds and claims live in the loop store**
  (`coding-loop/FR-547`). `mix lagrange.loop pause --change NAME --lifts COND` writes a
  `Lagrange.Loop.Store.Hold` row with a required lift condition; the
  watch lifts a row whose machine condition is met (a change landed, a
  lane handed back, a time passed) and lists the rest in `status`. The
  holds register file and its reading by hand each cycle go.
- The class table of `coding-loop/FR-228` gains rows for standing
  entries (`truth`, the repository config) and for holds and claims
  (`run`, the loop store); the import of `coding-loop/FR-232` stays the
  path for `decisions.tsv`.
- Related: `approve-small-work-by-a-standing-rule` keeps its own
  `openspec: [approval_rules:]` design; when it is built, its rules
  become `loop: [standing:]` entries of kind `approve`, not a second
  section. This change does not edit it.
- It deletes the holds register file as a source the orchestrator reads,
  and the skill text that keeps it outside the repository.
- New dependency: `declare-every-rule-in-one-registry`, which owns the
  rule shape and `mix gatehouse.rules`.

## Amendment 2026-11-21 (agent stores review)

The owner asked on 2026-11-21 to "unify and standardize how and where
orchestrator agent and other agents store their data", "closer to
openspec", reusing what exists, and to apply it to this change. A review
of the tree that day found the class table of `coding-loop/FR-228`
right but too narrow: it covers the orchestrator, while the gate tooling,
the steward and the loop's agents write about a dozen other stores.

- **Decisions have four homes.** The ledger `decision` (FR-196, FR-229),
  `~/.claude/orchestrator/decisions.tsv` (imported by FR-232), the
  steward's audit at `/var/lib/lagrange/steward/decisions.tsv`
  (`packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:1`), and
  `split-the-platform-and-product-orchestrators`, whose proposal has both
  orchestrators "append to the same `decisions.tsv`", the file FR-230
  makes a view nobody edits.
- **Telemetry is kept twice.** `record-agent-work-in-one-event-shape`
  adds `.git/gatehouse/events.jsonl` and keeps `ledger.tsv`,
  `friction.tsv`, `review.tsv` and `seat-history.tsv` with their own
  readers (`packages/gatehouse/lib/gatehouse/events/import.ex:1`).
- **Change folders hold undeclared files.** Open changes hold `scr/`
  (133 files), `person/` (74) and `proposed/` (16), and also `residue/`,
  `upstream/`, `spike/`, `patches/`, `check`, `sort.tsv` and `named.tsv`,
  which no schema names.
- **Local state has no root.** Stamps sit loose in `_build/`
  (`_build/gatehouse_prepared`, `_build/prepush.passed`), and state-home
  files use a different path each.
- **No record shape is shared.** The ledger, the events file, the
  lessons file and the steward audit each name the change, the task and
  the actor in their own way, or not at all.

Added:

- **One register of stores for every package** (`coding-loop/FR-705`).
  The class table becomes a register in `gatehouse`, the lowest layer,
  that each package adds its stores to through the `extensions:` modules,
  as the rule registry of `declare-every-rule-in-one-registry` does.
  Each row names the path or table, the class, the schema, the writer,
  the reader, how long it is kept and its merge mode. Two classes join
  the four: `telemetry` (per-checkout event files with no free text) and
  `local` (one person on one machine, never tracked). `mix
  gatehouse.stores` lists the rows and `--check` fails a writer with no
  row; `state classes|check` of FR-228 read the same register.
- **One record identity, keyed by OpenSpec ids** (`coding-loop/FR-706`).
  Every row of a `run`, `telemetry` or tracked journal store carries
  `at`, `repo`, `change`, `task`, `requirement`, `actor`, `session`,
  `kind` and `source`, with an unknown value null. The actors are
  `person`, `orchestrator`, `steward`, `loop`, `runner`, `subagent` and
  `unknown`.
- **A decision has one home** (`coding-loop/FR-707`): the ledger. The
  steward and both kinds of orchestrator write `decision` entries with
  their actor and repo; the steward's audit file and every
  `decisions.tsv` become views of FR-230.
- **A change folder holds only declared entries** (`coding-loop/FR-708`).
  The `lagrange` schema lists them: the artifacts, `rehearsal.txt`,
  `scr/`, `person/`, `proposed/` and `evidence/`. Anything else goes in
  `evidence/`. `mix openspec.check` refuses another entry in a change
  created after this change archives, and lists the older ones.
- **Tracked journals declare their columns** (`coding-loop/FR-709`).
  Every tracked append-only file begins with a header line naming its
  schema and columns, is declared `append_only:` (`verification/FR-1292`)
  and is written only by its command.
- **A store that repeats another is marked** (`coding-loop/FR-710`). A
  register row names `duplicate_of:` the store that holds the same
  facts, and `--check` lists every duplicate with its readers. Moving
  their readers is a later change.
- **Local state has one root per package** (`coding-loop/FR-711`):
  `$XDG_STATE_HOME/<package>/<repo-key>/` for a person's state on a
  machine (hosts, keys, queues) and `_build/<package>/` for a checkout's
  derived files. A new writer elsewhere fails the check; an existing path
  stays as a listed row.
- **Agents write stores through commands** (`coding-loop/FR-712`). A
  tracked journal and a view are `readonly:` paths for agent sessions
  (`verification/FR-1209`); an agent appends through the store's command
  (`ledger put`, `lagrange.lessons add`, the event writer).

Not changed: the four classes' meaning, the ledger, FR-229's decision
schema, FR-231's memory rule, FR-546 and FR-547. Not done here: moving the
gatehouse TSV readers onto the events file (FR-710 lists them first), and
editing `split-the-platform-and-product-orchestrators` while its loop
runs (task 8.6 does it after).

## Already Covered, Not Repeated

- `hand-the-orchestrator-to-a-fresh-session` (`coding-loop/FR-196` to
  `FR-199`, `FR-206`, `FR-207`) puts an orchestrator ledger in the loop
  database with the kinds `lane`, `merge`, `decision` and `plan`, makes
  `decision` immutable with a text of at most 280 characters, prints the
  whole picture by `brief --orchestrator`, writes a hand-off by
  `handoff --reason R --next TEXT` and fixes the concurrency rules. This
  change reuses the ledger and its commands as they are. It adds the
  classification, a schema for a decision's data, the rendered views, the
  memory scope and the import; it changes none of those requirements.
- `record-agent-work-in-one-event-shape` (`verification/FR-1127` to
  `FR-1129`, `coding-loop/FR-168` to `FR-171`) fixes the event envelope
  for gate outcomes and agent usage and holds no free text. A decision is
  text and belongs in the ledger, not in that events file; the class table
  says so. The one-time import of `FR-1129` is the pattern for
  `coding-loop/FR-232`.
- `keep-loop-agents-silent-until-the-handoff` (`coding-loop/FR-222`)
  defines the handoff record of a task or lane. The class table names it
  as run state in the loop store; this change defines no second record.
- `learn-from-each-incident` (`verification/FR-1013` to `FR-1018`) keeps
  `openspec/lessons.tsv` in git because its reader is the proposal flow.
  The class table agrees: a lesson is project truth and stays there.
- `learn-agent-practices-from-run-metrics` (`coding-loop/FR-204`,
  `FR-205`) keeps the practice file in the plugin. The same.
- `ship-the-orchestrator-skill` (`coding-loop/FR-120` to `FR-127`) names
  where the skill reads and writes; its text is updated in the tasks to
  name the commands of this change.

## Non-Goals

- A new database or a new event store. The store is the loop database that
  `hand-the-orchestrator-to-a-fresh-session` already adds.
- Parsing `merge-queue.md`. Its sections mix a queue, debts and notes
  with no schema; a person-run session enters its open items with
  `ledger put`, and the file is then replaced by a view of the queue.
- Moving specs, changes, tasks or lessons out of git. Project truth
  stays where review and history already are.
- Reading a person's memory content into the store. The memory command
  reads file names and the type each file declares, and prints; it never
  copies text.
- Replacing the person's decision on what a memory file is. A move is
  proposed and happens on a yes.
- Chat transcripts. They are not state in any class.
- Building the standing approval of `approve-small-work-by-a-standing-rule`:
  this change gives it the entry shape, not its approval logic.
- The rules registry itself: `declare-every-rule-in-one-registry` owns it.

## Metric

Not measured yet. The first 14 days after the first merge of this
change's tasks are compared with the 14 days before, on the same measures
as `keep-loop-agents-silent-until-the-handoff`'s `metrics --compare`.

- Reads a fresh orchestrator session makes before its first action, and
  the bytes of those reads: not measured yet; the target is the one call
  of `brief --orchestrator`.
- Decisions with all of evidence, undo or an explicit `none`: not
  measured yet; the target is all of them.
- Memory files typed as project facts: not measured yet; the target is
  none after the first run of the memory command.
- Files outside git or the store that a session writes state to: not
  measured yet; the target is none but the rendered views.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-228`, `FR-229`, `FR-230`, `FR-231`,
  `FR-232`, `FR-546`, `FR-547` and, by the amendment of 2026-11-21,
  `FR-705` to `FR-712`.

## Impact

- `packages/lagrange_loop`: a new `Lagrange.Loop.State` (the class table
  and its check), the schema of a decision's data in the ledger,
  `Lagrange.Loop.Views` (decisions and queue), `Lagrange.Loop.State.Memory`
  and `Lagrange.Loop.State.Import`, and the commands `state`, `view` and
  `import` of `mix lagrange.loop` and the MCP tools that mirror them;
  `priv/state_classes.tsv`.
- `packages/gatehouse_openspec`: the orchestrator skill names the
  commands and drops the direct file writes.
- Files outside the repository: `~/.claude/orchestrator/decisions.tsv` and
  `merge-queue.md` become rendered views after the import; nothing in this
  change deletes or edits them.
- Amendment 2026-11-21: `packages/gatehouse` gains `Gatehouse.Store`, the
  register, and `mix gatehouse.stores [--check]`; `priv/state_classes.tsv`
  becomes the loop package's contribution to it. `packages/gatehouse_openspec`:
  the `lagrange` schema lists a change folder's entries, and `mix
  openspec.check` gains the folder and journal-header checks.
  `Lagrange.Loop.Steward.Audit` writes ledger `decision` entries. The
  `readonly:` defaults of `packages/lagrange_gen/priv/base/.gatehouse.exs`
  gain the tracked journals and views.

## Depends on

- `declare-every-rule-in-one-registry` (amendment): a standing entry is
  one of its rules, listed by its `mix gatehouse.rules`.
- `union-merge-append-only-logs` (amendment 2026-11-21): the `append_only:`
  declaration a tracked journal uses.
- `declare-every-rule-in-one-registry` is needed only by task 7.1; the
  store register of `coding-loop/FR-705` refuses a duplicate id itself
  and joins the rule registry when that lands.
- Amendment 2026-11-22: `keep-loop-agents-silent-until-the-handoff` and
  `learn-agent-practices-from-run-metrics` are no longer dependencies.
  Each gives this change one row of the class table, which names its
  record before the record is built; the first only measures the Metric
  below, after the tasks land. The other dependencies in
  `.openspec.yaml` stay as they are.

## Consumers

- Every orchestrator session and every person who reads the queue.
  Escape hatch: before the import, nothing changes; after it, the view
  files are regenerated on demand and the source rows stay in the
  imported file.
- Standing permissions and holds (amendment): every orchestrator session
  and the watch. Cost: the person moves each standing permission into a
  `loop: [standing:]` entry with an owner and an expiry, and the
  orchestrator places holds with `mix lagrange.loop pause --change`. Escape hatch:
  a hold whose condition no machine can test carries a `person:` lift
  and stays until a person lifts it.
