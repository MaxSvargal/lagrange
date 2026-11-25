## Why

On dev1 on 2026-11-21 the coding loops spent hours waiting on themselves:

- A gate run holds its heavy seat while one of its steps runs on another
  seat (`packages/gatehouse/lib/gatehouse/heavy_run.ex:41`,
  `packages/gatehouse/lib/gatehouse/gates/overload.ex:246`), so the queue
  behind it waits on a machine that does no work.
- A gate run retries for its seat every second
  (`packages/gatehouse/lib/gatehouse/heavy_run.ex:30`), while a queued run
  only asks for it with its label
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:783`): a train
  prepush started later took the seat before the queue head that waited
  first.
- The overload rerun of a failed step on a clean `HEAD` the check host's
  mirror already held died with "fatal: Refusing to create empty bundle."
  (`packages/gatehouse/priv/mix/gate_slot.exs:989`), and a seat that
  refused to start a rerun was counted as the rerun failing
  (`packages/gatehouse/lib/gatehouse/gates/overload.ex:263`).
- `mix lagrange.loop status` and `answer` in RESHER ran past five minutes
  at 100% CPU, every sample inside the YAML parser: each change's
  `contract.yaml` was parsed once for its apps
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:941`) and again for
  every dependency edge onto it
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:69`).
- RESHER run 91 failed to prepare its slot: "could not touch
  .../_build/test/lib/gatehouse/.mix/compile.elixir: not owner". The coder
  runs as `dev2` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:22`)
  and compiled into the slot's `_build`, which the slot switch keeps
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:162`); Mix stamps a
  manifest with explicit times, which only the file's owner may do.
- Runs 91 and 152 (`{128, "fatal: invalid reference: loop/152-.../501ac85f"}`)
  then crashed with `Ash.Error.Invalid` "Invalid value provided for
  worktree", since the failure was written into the loop's `worktree`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:288`).
- A change whose loop failed stays out of the watch's starts until a
  person acts (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1160`),
  even when the failure was the host's and the next try would pass.

## What Changes

- **A run gives up its seat while a step of it runs elsewhere
  (`testing/FR-1448`)** and takes it back in arrival order after.
- **Gate runs and queued runs take a seat in one order
  (`testing/FR-1449`):** the order they began to wait in.
- **The commit always reaches the check host, and a refusal is no failed
  rerun (`testing/FR-1450`).**
- **A failed change is tried again, a bounded number of times
  (`coding-loop/FR-665`):** once its base moved or some hours after the
  failure, at most `failed_retries:` times, then a person item.
- **Each contract is parsed once (`coding-loop/FR-666`),** and not again
  in the next process while its text is unchanged.
- **A loop that cannot be placed ends as a recorded failure
  (`coding-loop/FR-667`).**
- **A coder running as another account builds in its own build root
  (`deployment/FR-494`),** and the slot switch removes build trees another
  account owns.

## Non-Goals

- Changing how many seats a host has, or the ceilings.
- Retrying refused, stalled or platform-crashed loops differently: they
  keep their own paths (`coding-loop/FR-476`, `coding-loop/FR-325`).
- Running the coder and the runner as one account.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1448`, `testing/FR-1449`, `testing/FR-1450` (added).
- `loop-watch`: `coding-loop/FR-665`, `coding-loop/FR-666` (added).
- `coding-loop`: `coding-loop/FR-667` (added).
- `loop-host`: `deployment/FR-494` (added).

## Consumers

- Lagrange itself (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`): its loops on dev1 and its lane gates on the Mac. A remote step no longer holds a heavy seat, a failed change is retried within its bound, and `mix lagrange.loop status` reads each contract once.
- RESHER: its loop on dev1, coded as `dev2` and run as `dev1`, builds under `_build/as-dev2` and no longer fails on another account's `compile.elixir`.
  Cost: one seeded build root per account per worktree, about the size of `_build/dev` and `_build/test`; one parsed-contract cache per account.
  Escape hatch: `health: [failed_retries: 0]` keeps every failed change for a person, as now; `GATEHOUSE_YAML_CACHE=off` keeps no parsed contract on disk.

## Impact

- `packages/gatehouse`: `HeavyRun.away/2`, arrival order, the queue's
  admission, `Gates.Overload` reruns, `gate_slot.exs` bundles.
- `packages/gatehouse_openspec`: `Contract.yaml/1` with its caches,
  `DependencyMet` reading each change's text once.
- `packages/lagrange_loop`: the runner's placement, `Slot.switch/4`, the
  coder's shell, the watch's retry of failed changes, the health settings
  `failed_retries:` and `failed_retry_hours:`, the steward's metrics.
- A per-account cache directory of parsed contracts
  (`~/.cache/gatehouse/contract-yaml`, `GATEHOUSE_YAML_CACHE`).

## Metric

`loop_idle_minutes_per_day`, lower: minutes per day in which a loop host
has approved work and no loop or gate step running. Falsified if, a week
after landing, dev1's daily figure is not below the week before.
