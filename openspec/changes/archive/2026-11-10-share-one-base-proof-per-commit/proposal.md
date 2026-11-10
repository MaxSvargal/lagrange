## Why

On 2026-11-10 the dev server's Lagrange watch started 8 loops over 3.5
hours. Each loop's preflight (`coding-loop/FR-021`, `coding-loop/FR-239`)
found its base neither at `refs/remotes/origin/green` nor in the finish
gate's ledger, so each ran its own whole `mix gatehouse.run prepush` of
the same base in `/tmp/loop-base-N`, while the green proof
(`deployment/FR-262`) proved the same main. Seven duplicate prepushes and
the green proof drove the load to 18 on 16 cores; tests flaked and
retried, and none finished after hours. The 8 machine loop seats were all
held by loops stuck in preflight, so no coder turn ran, newer changes were
refused and another product's loop could not start.

Two gaps let it happen. Nothing tells one prover of a commit that another
is already proving it. And a passing preflight never makes its base
proven for the next loop: the gate records its pass in the scratch
worktree's `_build/prepush.passed`, which the preflight deletes with the
worktree, and the green proof records its pass in its own prepush clone
or, scoped by `--since`, not at all.

## What Changes

- **One prover per base commit on a machine** (`coding-loop/FR-260`). A
  preflight proves its base holding a file named by the commit under the
  host profile's `root`, created exclusively and naming its owner, as
  `TurnSlots` holds a turn. A file whose owner is gone holds nothing.
- **A loop whose base is being proved waits for that proof and reads its
  verdict.** It waits on another loop's file or on the green proof's
  record, then returns no reasons when the base is proven and the
  prover's red reason when it is red; it proves only when the prover died
  without a verdict.
- **A passing preflight records its pass in the checkout's ledger**, so
  `Gatehouse.Gates.passed?/3` sees it and every later loop on that base
  skips the finish gate (`coding-loop/FR-239`).
- **The green proof names what it proves.** `lagrange-green` writes the
  commit and its process id to its mirror's `lagrange-green-proving` for
  the length of each proof and removes it after the verdict; the
  preflight reads it through the base's remote when that remote is a
  local mirror, and reads the mirror's `green` and
  `lagrange-green-failed` for the verdict.
- **The watch starts no code loop while its base is being proved**, and
  records the wait, so waiting loops hold no machine loop seat.
- **A loop on main starts from green** (`coding-loop/FR-261`). With no
  base given, or the base `main` or `origin/main`, the runner cuts the
  loop's branches from `refs/remotes/origin/green` and runs the preflight
  there, so it is proven and no loop proves main. It still lands on main.
  A change that differs on green, or any other base, keeps the base.

## Non-Goals

- The green proof waiting on a loop's preflight of the same commit. The
  green proof runs in the prepush clone through `lagrange-prepush` and
  does not read the profile's root; a preflight that started first and a
  green proof that starts after it both run, two provers where there were
  eight.
- A time limit on the wait. A prover that dies frees the wait at once;
  one that hangs held its seat before this change too.
- Keeping a red verdict for loops that start after the proof ended: they
  prove again, one at a time.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-260` and `coding-loop/FR-261`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Preflight`, a new
  `Lagrange.Loop.BaseProof`, `Lagrange.Loop.TurnSlots` (its owner check
  used for one named file), `Lagrange.Loop.HostProfile` (`proofs_dir`),
  `Lagrange.Loop.Runner` (passes it, and starts from green), `Lagrange.Loop.Git` (`start_point`) and `Lagrange.Loop.Watch` (the hold).
- `lagrange_host`: the `loop_host` role's `files/lagrange-green`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex` in Lagrange's own loop on
  the dev server, whose eight preflights proved one base at once.
- RESHER's loop on the same server, whose loops prove their base the
  same way.

Cost: one module of about 140 lines, a pass row the preflight appends,
four lines in `lagrange-green`, a start point of ten lines and a watch hold
of about thirty.
Escape hatch: `preflight: false` in the runner options; the profile's `root` pointed at a fresh directory drops every hold; `--base` naming a commit keeps a loop off green.
