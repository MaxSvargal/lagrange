> Superseded 2026-11-18 by `rebuild-the-gates-on-one-check-kernel`: the derived ratchet files become kernel ledgers. Ticked work stands; the change now depends on `rebuild-the-gates-on-one-check-kernel`.

## Why

Most failed commit gates were files a program could have written. Of
136 precommit runs in the last wave, 52 (38%) had a failed step, and 53
of the 76 failed steps were `package_surface`, `format` or `gettext`
regeneration; 3 of the 5 fix commits on `main` after lane merges were
derived files that two lanes regenerated differently (MEASURED
2026-11-05, research-experience proposal 2). `mix gatehouse.fix`
(`packages/gatehouse/lib/mix/tasks/gatehouse.fix.ex`) already runs each
failed step's fix, but only when an agent remembers to run it after a
failure.

Ratchets need hand edits in both directions. 129 tracked ratchet and
bookkeeping files hold 13,082 lines, 65 of them `*.ceiling` files
(MEASURED 2026-11-05). A lowered measure leaves its row high until
someone writes it; the last `mix openspec.check` of this wave asked for
`ops/baselines/cited_ids.tsv` to be lowered from 704 to 703 by hand.
`docs/agents/rules.count` disagreed with the count by one, and
`docs/agents/bytes.ceiling` rows were over by up to 330 bytes on files no
lane meant to grow.

Two docs are tables a program writes and every lane commits:
`docs/agents/gates.md` (15,546 bytes, generated between `gates:start`
markers by `mix gates.check --write`) and `docs/agents/codemap.md`
(generated between `codemap:start` markers). Each lane that adds a step
or a module rewrites them, and the merges conflict.

## What Changes

- **The commit runs the writers.** Before a commit is made, each
  regenerating step whose inputs the diff touches runs its writer and
  its output is staged into the same commit, within a stated time cap
  (format fits). Writers that need a compile (gettext, the api snapshot,
  the DSL cheat sheets) run first in the background gate run; their
  output is listed in the verdict and carried by the next commit or the
  hand-back, never turned into a red verdict.
- **A green run lowers its rows.** When every gate passes, each limit
  row above its measure is lowered to the measure plus its kind's
  headroom, and each debt row that no longer matches anything is
  removed, in a commit of their own that holds nothing else, never
  mixed into a lane's commit and never while the coding loop needs a
  clean tip.
- **Derived tables are not committed.** The gate table and the codemap
  tables are produced into `_build/docs/` and printed by
  `mix gatehouse.brief`; the committed docs keep their prose and point
  at the command.

## Non-Goals

- Owners and end dates of debt rows. `give-every-ratchet-an-owner-and-an-end`
  owns them; this change only lowers and removes rows.
- Paying down today's rows. `pay-down-the-ratchet-rows` owns that.
- Checking that a generated file matches its writer.
  `make-the-gates-agree` owns the check; this change runs the writer
  before the check can fail.

## Metric

- Precommit runs with a failed step: 38% today; target under 10%.
- Fix commits on `main` caused by derived files per wave: 3 today;
  target 0.
- Hand edits to ceiling, baseline and TSV files per lane (Edit, Write
  and shell edits on those paths in lane transcripts): counted at the
  first wave after landing; target 0.
- Committed generated doc bytes: about 18 KB today (the two tables);
  target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1037` to `testing/FR-1039`; modifies
  `testing/FR-301` (the codemap table is produced on demand, not
  committed).

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/scripts/` and
  `packages/gatehouse/priv/githooks/`: the pre-commit writer run.
- `packages/gatehouse`: `Gatehouse.Gates.fix/1`, `Gatehouse.Bookkeeping`,
  `Gatehouse.Table`, `Gatehouse.Codemap`, `Gatehouse.Brief`.
- `docs/agents/gates.md`, `docs/agents/codemap.md`: tables leave.
