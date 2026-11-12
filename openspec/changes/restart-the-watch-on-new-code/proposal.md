## Why

On 2026-11-12 the RESHER watch on the dev server (unit
`lagrange-loop-resher`, `mix lagrange.loop watch` in `~/loops/resher`)
had run for 20 hours when the checkout moved to a new base and a new
Lagrange pin (`deps/lagrange` at `faa9afa71`) at 15:44 and was compiled
at 15:47 into the `_build` the running BEAM loads from. Nobody restarted
the watch. At 16:13 it started the loops of three changes, and all three
crashed at once with `(UndefinedFunctionError) function
Lagrange.Loop.Git.start_point/3 is undefined or private`, raised from
`Lagrange.Loop.Runner.run/3` (`runner.ex:77`): `Runner` was loaded
lazily from the new beams and called `Git`, which the BEAM had loaded
from the old code hours before. Two loops already running went on over
the same mixed code.

`Watch.guarded/5` recorded each crash as a `crashed` event and ended the
loop `failed`, so by `coding-loop/FR-015` the watch does not start those
changes again: a defect of the machine became three task failures that a
person has to clear. Nothing in the watch or in a loop notices that the
code on disk is no longer the code in memory.

## What Changes

- At start the watch records its code identity: the SHA-256 of
  `mix.lock` and the loaded modules of the applications built from a
  path or git source. Before each tick it checks both
  (`coding-loop/FR-310`).
- On a change the watch runs no tick (no fetch, no start, no staging
  deploy), prints one line with the old and new identity, waits until
  the new identity reads the same on two checks and no loop runs in its
  BEAM (at most 30 minutes), then exits 75. Its OS service starts it
  again on the new code.
- Loops and plan runs check the same identity before each coder turn and
  gate check. On a change they record `code_changed`, keep their branch
  and exit 75 with no outcome; their unit, or the next watch, resumes
  them on the new code (`coding-loop/FR-311`).
- A crash with `UndefinedFunctionError`, `:undef` or `:badfun` while the
  identity reports a change becomes the same `code_changed` environment
  failure, not a `failed` loop. With unchanged code the same error stays
  a crash.
- A restart for changed code does not count toward the three orphanings
  of `coding-loop/FR-015`, and a plan run parked so is not held by
  `coding-loop/FR-281`.
- The systemd unit `setup` writes for the watch gets
  `RestartForceExitStatus=75`.

## Non-Goals

- Hot code reload. The BEAM supports it, but loops hold state across
  modules that no `code_change` callback describes; a fresh BEAM is the
  only state that is known to be coherent.
- Restarting on a change of the product's own code. The watch runs
  Lagrange's modules; a product module it does not load is not in the
  identity (design D2).
- A compile that fails. A watch that cannot compile on start fails as it
  does today, and its unit retries every 30 s; the health items report
  it.
- Updating the checkout. Whoever moves the base or the pin still does;
  the watch only stops running the old code once it moved.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-310` and `coding-loop/FR-311`.

## Impact

- `packages/lagrange_loop`: a new `Lagrange.Loop.CodeIdentity`
  (record, check, line); `mix lagrange.loop watch` and `run` record it at
  start; `watch_ticks` checks it before each tick and exits 75;
  `Lagrange.Loop.Runner` and `Lagrange.Loop.PlanRun` check it at their
  safe points; `Watch.guarded/5` classifies the crash; `Watch.ran/3` and
  the `coding-loop/FR-281` hold skip `code_changed` orphanings;
  `Lagrange.Loop.ServiceUnit` adds one unit line.
- `packages/lagrange_host`: none. The loop host role installs the unit
  `setup` writes; a converge picks up the new line.
- Ids `coding-loop/FR-310` and `coding-loop/FR-311` come from `mix
  gatehouse.openspec.id_next coding-loop --peek` and are not reserved; the
  orchestrator confirms or renumbers them.

## Consumers

- RESHER: when its `mix.lock` pin of Lagrange moves or its base moves,
  its watch stops starting loops into mixed code, restarts itself within
  about two ticks, and its loops resume from their branches instead of
  ending `failed`.
  Cost: about 85 ms of each 60 s tick (design, Measurements); one restart
  of the watch and of each running loop unit per code change.
  Escape hatch: a person who updates the checkout can still restart the
  unit by hand; the check then sees no change.
- Reelsberry, Axonn: the same through their pin.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
