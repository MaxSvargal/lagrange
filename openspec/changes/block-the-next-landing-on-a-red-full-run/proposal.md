**Status:** approved; `gates/FR-011` withdrawn 2026-12-14 by owner rule (`never-hold-development-on-anything-but-precommit`).

## Why

The owner asked on 2026-11-07 to make `prepush` faster without losing
reliability. The way to make it faster is to trust a recorded pass more:
`speed-up-the-dev-loop` keys a pass over its closure and a Molecule scenario
over its inputs, and `key-tests-over-the-lock-rows-they-reach` narrows
those keys further. Every such saving is only as good as the check that
catches a key that missed an input, and today that check is a person
noticing.

- **No run checks the keys.** Nothing runs the suite with no recorded
  pass after a landing. A test whose key missed a file, Molecule or plain,
  stays green until a person runs it. The withdrawn draft
  `report-what-the-canary-and-molecule-keys-miss` proposed a warn-only
  Molecule run for this; this change is the one owner of that backstop.
- **A warning does not stop the next landing.** A red base is read by
  whoever pushes next, if they read it. The lane that lands on top of a red
  head inherits a failure it did not cause and cannot tell from its own.
- **The result names a head and not a range.** Several heads land between
  one full run and the next. A failure on the newest names that head, and
  the commit that broke it is somewhere behind it.
- **`prepush` is the only place a full run could sit, and it is too
  slow.** The 2026-11-06 run took 37 minutes, 26.6 of them in the `affected`
  step. A full run per landing in the gate would cost far more than the
  keyed run saves. The full run belongs after the push, on a machine nobody
  is waiting at.

## What Changes

- **A keyless full suite runs after each push to `main`
  (`gates/FR-010`).** The loop runner on the server fetches the remote,
  and for the newest head with no result runs every test file with no
  recorded pass and no credential in its environment, under a heavy-run
  hold. It names the files it cannot run without a key. Heads that land
  while it runs are one next run, on the newest. A test that fails and
  passes alone is `warned`, not red (`testing/FR-1006`). The result is a note
  on the head, pushed to the remote, so every checkout reads it.
- **Withdrawn 2026-12-14 by owner rule** (`never-hold-development-on-anything-but-precommit`, `coding-loop/FR-10026`): only precommit refuses a landing, so `gates/FR-011` is withdrawn and its tasks 3.1 and 3.2 are not built. A red full run opens fix-forward work for its range instead (`gates/FR-012`); the full run, its range report and the Molecule backstop (`gates/FR-010`, `FR-012`, `FR-013`, `testing/FR-1131`) stay.
- **A red result stops the next landing (`gates/FR-011`).** While the
  newest result on `main` is red and no later head is green, the lander
  (`coding-loop/FR-155`) takes no entry except one declared
  `--fixes HEAD`, a fix or a revert of the range. A green run on a later head
  lifts the block. A person can clear it by hand with a reason. A result
  the lander cannot read blocks nothing and warns.
- **The failure names the commit range (`gates/FR-012`).** The refusal
  and the report print the last green head, the red head, the commits
  between them with their lane merges, and the failing files with their
  first failure line, and the command that reproduces the first.
- **The Molecule backstop is part of it (`gates/FR-013`).** The full suite
  includes every tagged Molecule file. A pass it contradicts is red and is
  removed from the store. No second, periodic Molecule run exists.
- **The heavy tier runs from scratch in it (`testing/FR-1131`).** The
  full run covers every `integration_docker` file, the container drills
  too, with every shortcut of `slim-the-docker-tier` off: no image cache
  or baked layer, clusters created at run time, no fact cache, the host
  converge's SSH settings and every dropped replay. It is where each
  shortcut meets the real thing.

## Non-Goals

- Running the full suite inside `prepush` or the landing's finish gate. It
  runs after the push. A landing that passed its keyed gate still lands.
- Blocking a push to a branch other than `main`, or a lane's commits. Only
  the landing queue and a push to `main` read the block.
- Running tests that need credentials. Those tiers stay on their own gates
  (`mix test.live`); the full suite lists them as not run.
- Choosing which landing broke the base. The note names a range, and
  `git bisect run` over it is the person's or the lane's.
- Reverting for anyone. A revert is a landing like any other, declared
  `--fixes`.
- Making the full suite fast. `slim-the-docker-tier` and
  `make-tests-fast-by-construction` make its heavy part cheaper.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-010` to `gates/FR-013`.
- `testing`: adds `testing/FR-1131`.

## Impact

- `ops/lib/canary.ex` (the model for a run after the push) and a new
  `Ops.FullRun` with `mix lagrange.full_run [SHA]`.
- `packages/lagrange_loop`: the runner's watch for a moved `main` and its
  start of the full run.
- `packages/gatehouse`: `Gatehouse.MainRed` (the note reader, the block and
  its clear), `mix gatehouse.main_red`, and the lander's check
  (`land-every-lane-through-one-queue`).
- `.githooks/pre-push` for a manual push to `main`: a patch waits in this
  change's `patches/` for a person (a protected path).
- `packages/gatehouse/priv/refusal_fixes.tsv` (two rows) and
  `docs/agents/gates.md`.
