## Context

`mix gatehouse.fix` runs failed steps' fixes; `Gatehouse.Bookkeeping`
parses and lowers ratchet rows; `give-every-ratchet-an-owner-and-an-end`
gives every limit kind a headroom; `hand-back-a-lane-after-a-trial-merge`
moves the gate beside the agent with a `PreToolUse` refusal and a
`PostToolUse` run. This change uses those seams so the agent never edits
a derived file or a ratchet row.

## Decisions

### D1. Writers run within a time cap, the rest in the background

`PreToolUse` is reserved for checks that take milliseconds or a few
seconds (`hand-back-a-lane-after-a-trial-merge` D1 keeps only the
guards there). So the commit hook runs `mix gatehouse.fix --staged
--cap 3s`: the fix of each step whose `paths:` match the staged files
and whose fix is a writer (`{:run, command}` with `--write`), cheapest
first, and stages their output, stopping at the cap. A writer that
needs no compile (`mix format` on the staged files) fits; the cap is
`MEASURED` in task 2.2 and recorded in `docs/agents/measurements.md`.

The writers that do not fit (the api snapshot, the DSL cheat sheets,
gettext, which need a compile) run first in the background gate run
(`hand-back-a-lane-after-a-trial-merge` D1), before its steps, on the
compile the run makes anyway. When a writer changes a file, the run
judges the tree with the writer's output, records its verdict with a
`derived:` list naming the files, and leaves them in the working tree;
the next commit or the hand-back carries them, and the hand-back
refuses uncommitted work as it does any other. A derived difference is
therefore never a red verdict. When the loop drives (`GATEHOUSE_LOOP`
set), no background run starts, and the loop's own check runs the
writers through `mix gatehouse.fix` before it judges. Alternative: fix
after the commit with an amend (rejected: amending under the agent
rewrites a commit it already reported).

### D2. Lowering on green, in a commit of its own

After a green background run, `Gatehouse.Bookkeeping.lower_all/1`
writes lowered rows and removes stale debt rows, and commits them in a
commit of their own, `Lower ratchet rows`, holding nothing else and
naming each row. It never stages them for a lane's next commit, so a
lowered row never mixes with the lane's work and a revert of either
leaves the other. It writes nothing when the working tree holds any
other change, and nothing while the coding loop drives the session
(`GATEHOUSE_LOOP` set), because the loop needs a clean tip to rebase
and land; the next green run in a person's session, or `mix
gatehouse.lower --commit` by hand, lowers them then. A red run writes
nothing, so a row never falls on a broken measure.

### D3. Tables in the build directory

`Gatehouse.Table` and `Gatehouse.Codemap` write to `_build/docs/` and
`mix gatehouse.brief --gates` and `--codemap` print them. The docs keep
the prose and a line naming the command.

This changes the living `testing/FR-301`, which has the gate compare a
committed codemap table with a fresh generation: with no committed
table there is nothing to be stale, so the requirement is modified to
produce the table on demand. It also reconciles with
`make-the-gates-agree` task 2.3, which moves the codemap check into the
`generated` step's rows: this change, landing after it, removes the
codemap row from `.gatehouse.exs` `generated:` and drops the committed
gate table's comparison from `mix gates.check --write`, leaving the
`generated` step with `prewarm_lock` and the other files that stay
committed.

The living `verification/FR-046` said the same of the gate table: `mix
gates.check` failed when the committed table differed from the aliases.
It is modified the same way: the brief prints the table, and `mix
gates.check` keeps only its refusal of a step with no fix. Lagrange
drops its `codemap` precommit step, which had nothing left to compare;
`Gatehouse.Steps.step(:codemap)` stays for a product that wants the
generation itself checked, and the maintenance pass loses its codemap
step.

## Reuse record

- `mix gatehouse.fix` and each step's `{:run, command}` fix for D1.
- `Gatehouse.Bookkeeping` and the kinds' headroom from
  `give-every-ratchet-an-owner-and-an-end` for D2.
- `Gatehouse.Table`, `Gatehouse.Codemap`, `Gatehouse.Brief` for D3.
- Rejected: a `pre-commit` framework hook manager (a second hook
  system); git `clean`/`smudge` filters for the tables (they run on
  checkout too and hide the source of a diff).

## Enforcement

- `testing/FR-1037` and `FR-1038`: hook and bookkeeping tests with
  fixture repositories.
- `testing/FR-1039`: the doc rule refusing a committed marker.
- `testing/FR-301`, modified: the codemap brief test.

## Risks / Trade-offs

- [A slow writer at commit] only writers whose inputs the diff touches
  run, under a stated cap; the rest run in the background on the
  compile the gate makes anyway.
- [A lowered row lost to a revert] lowered rows travel in their own
  commit, so reverting a lane commit keeps them and the reverse.
- [Agents read the tables in docs] the codemap prose names the brief
  command, and the lane brief prints both.

## Migration Plan

D3 first (removes conflicts at once), then D1, then D2.

## Open Questions

None.

`verification/FR-046/S1` keeps its title, since a modified requirement
carries every scenario it had: a step with no fix has no complete table
row, and `mix gates.check` still fails on it. The new behaviour is `S3`.
`.gatehouse.exs` is protected, so its `maintain` codemap step stays; it
now writes `_build/docs/codemap.md` and touches no committed file.
