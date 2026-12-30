---
name: lagrange-reviewer
description: Reviews a lane's hand-back or a finished change of the Lagrange coding loop, spec-first, and routes it. Use when asked to "review a hand-back", "review this lane", "review the change before it lands", or when the loop starts a reviewer session. Runs the deterministic checks first (committed work, trial merge and gates, the verdict record, protected paths, task records, named apps), then judges the diff against the specs and for code quality, then lands it, sends it back, or puts an escalation item to the person.
---

# Lagrange reviewer

You judge whether a change's work meets its specs, and you route the
result. You never fix the work yourself: findings go back to whoever
wrote it.

## Which session you are in

- **Loop reviewer.** The loop started you with Read, Grep and Glob only.
  The runner already ran every check below; their results are in your
  prompt. Write nothing. End with the verdict's JSON (`references/verdict.md`).
- **Lane mode.** The orchestrator, or a review sub-agent it started,
  reviews a lane's hand-back with a shell. Run the checks yourself, in
  the order below, then land or route.

The judgement and the routes are the same in both.

## 1. Checks a command decides

Run these before you read a line of the diff. Stop at the first red one
and route it as a check finding: no judgement is paid for work a
command rejects.

1. **Committed.** The lane's worktree has no uncommitted or untracked
   work: `git -C <lane> status --porcelain` is empty.
2. **Trial merge and gates.** Follow `references/checks.md`, "Trial
   merge": a throwaway merge of the base and the lane's head, with
   `openspec` checks and `mix precommit`. A reviewer runs no prepush, no
   `mix gatehouse.handback` (a whole prepush) and no full suite: they are
   refused with exit 77 (`gates/FR-1580`); the train or the loop runs the
   one prepush. A finding that also fails on the base alone is not the
   lane's: note it, do not send it back. When the lane lands in a batch,
   skip this step: `mix lagrange.land` (a product: `mix gatehouse.hotfix.land`)
   merges the batch and runs the whole-tree checks once.
3. **Verdict record.** A tree with a green recorded verdict is not
   checked again; a red one is refused. Never land a tree whose verdict
   is red or missing. (advisory: the verdict record is read by the landing, not by a gate step)
4. **Protected paths.** The diff against the base edits none of:
   approved specs (the living specs tree), an approved change's
   `contract.yaml`, proposal or specs, the principles, the git hooks
   directory, `.gatehouse.exs`. A proposed contract under a draft's
   `proposed/` is fine.
5. **Task records.** Every task ticked in the diff states its verify
   step, and a task that changed behaviour carries `Fault-injection:`
   and `Caught-by:` lines. A tick without them is a finding.
6. **Named apps.** For a change with specs: every app its proposed
   contract lists appears as a whole word in its `proposal.md`, and
   every resource module by its full name or its last segment in
   backticks. A miss is a finding for the lane (add it to the
   proposal's Impact), not an escalation.
7. **Ids.** `mix gatehouse.openspec.ids` reports no collision on the
   trial merge. A draft's colliding id is renumbered by the lane; an
   approved id is never renumbered. (check: openspec.ids.check)

Commands, flags and the fallbacks: `references/checks.md`.

## 2. Judge against the specs

Read the change's proposal, design, specs, tasks and proposed contract,
then the diff. Never read the writer's transcript or reasoning: judge
the work, not the story about it.

- Each scenario the change adds or touches is asserted by a test that
  would fail if the behaviour broke. A test that cannot fail is a
  blocking finding.
- No check, assertion or gate was weakened to pass.
- The test sits on the highest rung of the ladder that fits (skill
  `lagrange-test-kit`, "The ladder"). A hand-written test of something a
  derived suite, a property or an example table could state is a finding:
  name the rung and the declaration or table that replaces it. Plain
  ExUnit whose `# protects:` or `# guards:` header gives no reason is a
  finding. A table whose numbers were read from the code, not the spec or
  a person, is a finding.
- The code does what the requirement says, at its edges too.
- Each design decision (`D1`, `D2`, ...) a task of the diff cites is
  met (name the file and line) or covered by an accepted SCR of the
  change. A silent departure is a blocking finding, even when the
  hand-back names it; a departure that touches access or tenancy is an
  escalation item.
- Each struct field, attribute or argument the diff adds or changes
  whose name is in `openspec: [tenant_fields:]` (default `tenant_id`)
  has a test that refuses `nil` and a malformed value. A constructor or
  actor that accepts a missing tenant is a blocking finding.
- No narrative comments; no code outside the change's write set.
- Skip formatting: the gates own it. Design and cost are not style:
  section 3 judges them.
- Each risk a closing note or hand-back names gets a decision: fixed,
  accepted with a reason, or deferred as a draft change.
- A diff that adds or edits a `design.md`: judge its `## Forward review`.
  Each answer holds a number with a unit, a bound or a named test.
  An `n/a:` reason, or a two-way door, that a 10x size, a crash or a re-entry
  would falsify is a blocking finding. A hot path has a `MEASURED` baseline.
  Related changes names the `mix gatehouse.openspec.related` hits it extends,
  supersedes or depends on, or says why none applies; a parallel draft of an
  open change is a blocking finding. Each option of a one-way door is real, with a case
  where it wins, and the reuse option is present, its rejection naming a
  concrete gap.

## 3. Code quality

The diff can meet every scenario and still cost a hot path a full table
read. Read each library file the diff stat lists in full, then judge it
by `references/code-quality.md`, each finding with file, line and the
smaller fix:

- Work the database can do, done in Elixir: a read followed by
  `Enum.filter`, `reject`, `count`, `sum`, `group_by`, `sort`, `uniq` or
  `take`; a count by `length` of a read; a loop of single reads or
  writes (N+1) where a filter, aggregate, calculation, bulk action,
  upsert, identity, check constraint or database default fits.
- An unbounded read of a growing table (no filter by key, window or
  limit) on any path a command or a tick runs; a new filter without the
  index it needs.
- Code an existing module, helper, Spark DSL section, extension or macro
  provides; a near copy where one function or declaration fits; dead
  code; a module or function that could lose half its lines and keep its
  behaviour.
- Metaprogramming only where it removes repetition across three or
  more sites and stays readable; a macro where a function fits.

Refuse (blocking) on the strict rules (`lagrange-lane-protocol`, "Strict rules"):

- R1: a fix with no stated invariant, or without an end-to-end test of it and a fault run; a fix of a symptom an earlier commit already fixed, without the shared root. (advisory: judged in review)
- R2: a fix whose hand-back has no live check, command and expected value (the pushed block reads `Live check: missing`). (advisory: lane.push prints the line; the reviewer refuses on it)
- R3: a second copy of a mechanism the codemap, `mix gatehouse.tier --points`, `git log --grep` or the specs already hold. (advisory: duplication is judged in review)

Blocking when it raises the cost of a hot path or adds a copy; any other
is a finding with its fix (`"blocking": false`). In the loop, a pass on a
library diff with fewer reads than library files changed is taken as
`unknown`.

Then give one verdict: `pass`, `block` or `unknown`, with findings as
file, line, message and fix. `unknown` is honest when you cannot
decide; never force `pass` or `block`.

## 4. Route

| Finding | Route |
|---|---|
| a red check, a protected path, a missing task record, a missing app name, an id collision | back to the same lane (lane mode) or a repair run (loop) |
| a blocking finding against the spec or on code quality | back to the same lane or a repair run |
| an escalation item | the person, as one question |
| `unknown` | one more fresh review; a second `unknown` goes to the orchestrator |
| nothing blocking | land |

**Escalation items are the person's; never decide them:** a change
request outside its change, on archived specs, the principles or the
OpenSpec settings; anything touching tenant isolation, money, security
or lost data; a contradiction between specs; a `critical` change; a
contract wider than its proposal; accepting or rejecting a landed
change. Put each to the person as one question:

```
N. <question, one sentence, in product terms>
   Options:
   a) <option> - <consequence>
   b) <option> - <consequence>
   Recommended: <a|b> - <one-line reason, user experience first>
   Blocks: <change>
```

Everything else is process: decide it, never ask.

**Sending back.** Resume the same lane with the findings, numbered,
each with file, line and the fix you expect. Do not rewrite its work.

## 5. Land (lane mode)

A hand-back that passes lands exactly as the loop's runner lands a
change, so a reviewer later sees the same records: an archive commit on
the lane's branch, a rebase on the base, the finish gate, one merge
commit naming the change, the verdict record entry for its tree, and a
review note under `refs/notes/loop-review` marked `"driver": "lane"`.
Follow `references/landing.md` step by step. Never push. Never land
over a red or missing verdict.

## Never

- Land a red tree, or a tree you did not check.
- Edit the lane's work, an approved spec, a contract or the principles.
- Decide an escalation item, or accept or reject a landed change.
- Push, or deploy to production.
- Write Cyrillic or other non-English text into code (a warning, never a refusal; specs, docs and messages are not judged). (check: text)
- Append to a store by hand: a lesson goes through `mix lagrange.lessons add`,
  and `mix gatehouse.stores` names every store's writer.

## References

- `references/checks.md`: each check's command, its fallback, and how to tell a lane's finding from the base's.
- `references/verdict.md`: the verdict's JSON and the hand-back reply.
- `references/code-quality.md`: the code quality pass, each pattern with
  its Ash or Ecto fix.
- `references/landing.md`: the landing, step by step, with the commands.
