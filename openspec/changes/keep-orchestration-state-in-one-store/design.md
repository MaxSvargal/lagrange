## Context

The orchestrator's state is scattered by accident. `hand-the-orchestrator-to-a-fresh-session`
(`coding-loop/FR-196`) gives the loop database an orchestrator ledger
(kinds `lane`, `merge`, `decision`, `plan`; a decision is immutable and
at most 280 characters with a small `data` map) and a `brief
--orchestrator` command that prints the whole picture as a pure function
of the database and the base ref. That draft does not say what else is
state, where it should live, what a decision must carry, or what becomes
of the files that exist today: `~/.claude/orchestrator/decisions.tsv`
(columns date, session, repo, what, why, evidence, undo; about 160 rows)
and `merge-queue.md` (a queue, debts seen and notes in one file).

`record-agent-work-in-one-event-shape` keeps a different thing: an events
file beside the catch ledger, with no free text. A decision is text, so
it does not belong there.

## Decisions

### D1. Four classes, split by who reads and how long it lives

| Class | Holds | Lives | Read by | Home |
|---|---|---|---|---|
| `truth` | specs, changes, `tasks.md`, ADRs, lessons | the project | every agent and person | git |
| `run` | ledger entries, handoff records, run events | until archived | loop and orchestrators | loop store |
| `preference` | how a person works, not a project fact | the person | that person's sessions | Claude memory |
| `view` | rendered `decisions.tsv`, `merge-queue.md` | until re-rendered | a person or a tool | file, never edited |

A lesson stays `truth` because its reader is the proposal flow
(`learn-from-each-incident`). A handoff record is `run`
(`keep-loop-agents-silent-until-the-handoff`). The table is a file in the
loop package so that a check can compare writers to rows; a class system
that lives in prose is the situation today.

### D2. The ledger is the store; no new database

`coding-loop/FR-196` already adds the ledger, its commands, its rules for
concurrent clients and `brief`. This change adds only a schema for a
decision's `data`, because a decision is the one entry whose later reader
needs more than a line: the evidence to check it and a way to undo it. Both
are bounded (140 characters, 5 references) so the 280-character text rule
and the brief's cap still hold. Alternative: free text in `why`
(rejected: the existing `decisions.tsv` has `evidence` and `undo` columns
because the orchestrator needed them, and a column that is optional in
text is empty in practice).

### D3. A reversal is a new decision

A decision cannot be edited (`coding-loop/FR-196`). An undo that the
orchestrator performs is a decision with `reverses: KEY`; the brief and the
view mark the reversed one. Undo as a command is stored in the earlier
decision so the orchestrator or a person can run it from the brief.

### D4. Views are rendered, checked, never read

A file view is convenient for a person with a pager and for tools that
want a path. It is dangerous as input, since an edit would diverge from the
store. So the header carries the body hash, `view --check` reports drift,
and a source test pins that no code reads the default paths. The next
session's brief is `brief --orchestrator`, not a file.

### D5. Memory is classified by front matter only

Memory files are a person's private notes, outside the repository. The
command reads names and the declared type, prints a proposed home and the
move command, and copies nothing, since memory may hold material the
person has not put in a project. The move itself is a command the person
runs. Alternative: move project-typed files automatically (rejected: wrong
guess cost is a lost preference).

### D6. The import is idempotent and leaves the source alone

The rows are keyed by their hash, so a second run adds nothing, and the
source file is never edited. Too-long fields are cut and counted; evidence
that is not a reference (chat remarks) is dropped and counted, since the
point of the schema is checkable evidence. After the import a person
replaces the file by `view decisions` when they trust the count; the
orchestrator skill says so. `merge-queue.md` is not parsed: it has no
schema, and a session enters its open items with `ledger put` once.

## Reuse record

- Reused: the ledger, `ledger put|done|list`, `brief --orchestrator` and
  `handoff` of `hand-the-orchestrator-to-a-fresh-session`; the idempotent
  import pattern of `verification/FR-1129`; the handoff record of
  `keep-loop-agents-silent-until-the-handoff`; the orchestrator skill of
  `ship-the-orchestrator-skill`.
- New: the class table and its check, the decision data schema, two
  renderers, the memory listing, the decisions import.
- Rejected: a second database; storing decisions in the gate events file
  (no free text there); automatic memory moves; parsing `merge-queue.md`.

## Enforcement

- `coding-loop/FR-228`: tests in `lagrange_loop` over the shipped table
  and a fixture skill text.
- `coding-loop/FR-229`: tests over the ledger with fixture decisions.
- `coding-loop/FR-230`: tests over a fixture ledger and a source search.
- `coding-loop/FR-231`: tests over a fixture memory directory.
- `coding-loop/FR-232`: tests over a fixture `decisions.tsv`.
- Each task's Fault-injection and Caught-by lines are in `tasks.md`.

## Risks / Trade-offs

- [The ledger is not on the tree] every requirement here depends on
  `hand-the-orchestrator-to-a-fresh-session`. The tasks are marked
  blocked on it; nothing here is written to the ledger's schema before
  that change lands, and the class table is written against its kinds.
- [A strict decision schema slows the orchestrator] five fields a
  decision. The orchestrator already writes `what`, `why`, `evidence` and
  `undo` in `decisions.tsv`; the schema keeps that, and `undo: none`
  is a valid answer.
- [Views drift] a person edits the rendered file. `view --check` says so
  and the next render restores it; the ledger is the truth.
- [Memory guess wrong] the command only proposes.

## Migration Plan

The class table and check, then the decision schema, then the renderers,
then the import (run once by the orchestrator after a yes), then the
memory listing, then the skill text. Until the import, the files stay as
they are and the orchestrator keeps writing them; after it, new decisions
go to the ledger and the files are regenerated.

## Open Questions

1. Which `data` fields the ledger's "small data map" allows
   (`coding-loop/FR-196`) is not fixed in that draft. This change assumes
   the five fields of `coding-loop/FR-229` fit; task 2.1 reads the
   ledger's limit once it is on the tree and renumbers the bounds if they
   do not.
2. Where the person's memory directory is for a given account is
   configuration of the client, not of the project; the command takes it
   as an argument and assumes no default.

## Amendment 2026-11-18 (rules and gates review)

Grounding, checked on this tree:

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/holds.md:6-9`
  tells the orchestrator to record every hold in a register "outside the
  repository", with its lift condition, and to read it each cycle.
- `Lagrange.Loop.Store.Hold` already holds `target`, `reason`, `by` and
  `lifts` (default `"resume"`), and the watch reads `:active`
  (`watch.ex:1494`); `LimitHold`, `LoadAdmission`, `Spend` and
  `StreamCost` write machine lift texts there.
- `mix lagrange.loop claim CHANGE` and `release CHANGE` exist
  (`Lagrange.Loop.Claims`, `coding-loop/FR-241`).
- `Lagrange.Loop.Store.LedgerRule` gives a `lane` entry the states
  `running`, `handed_back`, `landed`, `parked`.
- Standing permissions are a person's Markdown file in the home
  directory; nothing in a repository declares them, so no check sees an
  owner or an end (rules review F15).

### D7. A standing permission is config, listed as a rule

A standing permission is a person's decision that outlives a session, so
it is project truth: it lives in `.gatehouse.exs` under `loop: [standing:]`,
which agents may not write. Each entry carries an owner and an expiry so
it ends unless renewed. The loop package contributes each entry to the
rules registry of `declare-every-rule-in-one-registry` as
`standing/<id>`, so the agent and the person read it where they read
every other rule. A use is recorded as a `decision` whose evidence cites
`standing:<id>` (the reference shape of `coding-loop/FR-229`); the
ledger refuses a citation of an unknown or expired id. Alternative: a
ledger kind `standing`. Rejected: an agent can write the ledger, and a
permission an agent can grant itself is not a permission.

Enforcement: `Lagrange.Loop.Config` validation (shape), the registry
contribution (listing), `Lagrange.Loop.Store.LedgerRule` (citation) and
the watch (expiry item).

### D8. Holds reuse `Store.Hold`; the lift is a small grammar

The orchestrator's holds go into the table the loop's own holds use, with
`pause --change NAME --lifts COND`. COND is one of four forms. Three are
tested by the watch on each tick (`landed:`, `handed_back:`, `at:`) and
lifted with `lifted_by: watch`; `person:` stays until someone lifts it.
Free text is refused because a condition no reader can test is what
made the register a manual chore. Claims stay the refs of
`coding-loop/FR-241`; the register's "claim" rows become `claim` and
`release`. The class table gains rows for both.

Enforcement: the `pause` command's parser, the watch tick in
`Lagrange.Loop.Watch`, `status`, and a source test over the shipped
orchestrator skill (`coding-loop/FR-547/S4`).

### Reuse record (amendment)

Checked: `Lagrange.Loop.Store.Hold` (reused), `Lagrange.Loop.Claims`
(reused), `Lagrange.Loop.Store.LedgerRule` (gains the citation test),
`Lagrange.Loop.PriorityHold` and `LimitHold` (examples of machine lift
texts; unchanged), `Lagrange.Loop.Config` (gains `standing:`).
`approve-small-work-by-a-standing-rule` designs `openspec: [approval_rules:]`;
it is unbuilt, and when built its rules are `standing:` entries of kind
`approve`, not a second section.

### Forward review (amendment)

- Deletes: the holds register as an input, and the skill text that puts
  it outside the repository.
- A person moves each standing permission into a `standing:` entry once;
  until then no `decision` can cite it, so the orchestrator stops using
  an undeclared permission at once.

## Amendment 2026-11-21 (agent stores review)

A review of where agents and tools write on 2026-11-21 found four homes
for a decision (the ledger, the orchestrator's `decisions.tsv`, the
steward audit at `packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:1`
and the split change's per-kind file), gate telemetry written twice (the
events envelope and the tsv files `packages/gatehouse/lib/gatehouse/events/import.ex:1`
imports), loose entries in change folders, no root for local state, and
no shared record shape. The classes of D1 stand; this amendment makes
them a register every package fills.

### D9. The register lives in gatehouse, the loop contributes

Every package writes stores, so the register belongs to the package all
of them depend on. It reuses the rule registry's shape (rows contributed
by modules under `extensions:`, duplicate ids refused by the register
itself, so it does not wait for the registry, which it joins once built);
the loop's
`priv/state_classes.tsv` becomes its contribution and `state classes`
reads the register. Two classes are added because D1's four do not fit
them: `telemetry` (no free text, one per checkout, under the git common
dir) and `local` (one person, one machine, never tracked).

| Class | Home | Merge |
|---|---|---|
| truth | the tree, under `openspec/` or a package | union for journals, rewrite for artifacts |
| run | the loop store | database |
| preference | harness memory | none |
| view | a rendered file | rewrite, never read |
| telemetry | `<git-common-dir>/<package>/` | none |
| local | `$XDG_STATE_HOME/<package>/<repo-key>/`, `_build/<package>/` | none |

Alternative rejected: a register per package. Two packages then claim
one path without either noticing, which is how `friction.tsv` came to
repeat the events store.

### D10. One identity, OpenSpec ids as the keys

Every store answers "which change, task and requirement, who, in which
session". The nine fields are the join keys; a row's schema maps them to
its own columns, so no file is rewritten to adopt them. A dangling id is
reported, not refused, by the user rule: the act already happened.

### D11. Decisions have one home

The steward's audit and the orchestrators' tsv files become views of
ledger `decision` entries filtered by `actor` and `repo`. This settles
the split change's per-kind file: task 8.6 amends it after its loop
lands, so its running work is not reopened.

### D12. Change folders declare their entries

The schema lists the entries; anything else goes under `evidence/`. The
check refuses only changes created after this change's archive day:
older open changes are listed, archived ones never touched, so no
history is rewritten.

### D13. Journals carry a header and one writer

A union-merged journal is safe only if every writer agrees on its
columns. The header names the schema version, `append_only:` keeps
rewrites out, and the one command is the only writer. Agents reach it
through `readonly:` paths (`verification/FR-1209`), so a direct append is
refused with the command's name; a person is never blocked.

### D14. Duplicates are marked, not moved

Moving the readers of `friction.tsv` and the other tsv files onto the
events store touches several packages' reports; this amendment only
marks each with `duplicate_of:` and lists its readers. Moving them is a
later change sized by that list.

### Reuse record (amendment 2026-11-21)

Checked: the rule registry of `declare-every-rule-in-one-registry`
(shape reused), `priv/state_classes.tsv` (becomes a contribution),
`Gatehouse.Events` (the telemetry store, unchanged),
`append_only:` and the union driver of `union-merge-append-only-logs`
(reused), `readonly:` of `verification/FR-1209` (reused),
`Lagrange.Loop.Steward.Audit` (writes the ledger), `mix lagrange.lessons`
(writes the header once). No new database, file format or daemon.

### Forward review (amendment 2026-11-21)

- Deletes: three decision files as inputs, and free-form files in new
  change folders.
- Two-way door: the register is data, the checks are warnings or
  refusals of new paths only; dropping a row restores the old state.
- Load: `--check` reads the register and greps the packages' sources for
  path literals, O(source files); it runs in `precommit` only when a
  register row or a writer module changed.
- Failure: a missing register row fails the check, never a write at run
  time; a dangling id is a warning.
- Security: `local` and `telemetry` paths are refused in git, so a
  person's state never reaches a commit.
- Public interface: `mix gatehouse.stores [--check] [--json]`, `stores:`
  in `.gatehouse.exs`, `view decisions --repo --actor`, the `# schema:`
  header line.
- Second step: move the readers of each `duplicate_of:` store, then drop
  the duplicate.
