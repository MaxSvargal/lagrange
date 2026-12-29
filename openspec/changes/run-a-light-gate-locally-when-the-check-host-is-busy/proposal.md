## Why

Owner rule 2026-12-04: a light gate (`precommit`, `precommit-step:NAME`, `files:...`, `mix:SPEC`) that the check host refuses as busy (`lagrange-lane-gate` exit 75, "every seat busy" or "the host is busy") runs on the caller's own host at once, instead of waiting or failing; a heavy gate (`prepush`, `step:NAME`) keeps waiting for the check host.

The callers inside the VM already overflow at once: the precommit offload (`Gatehouse.GateSlot.Offload`, `testing/FR-1247`), the overload rerun of a precommit step (`testing/FR-1476`), the loop's routed gate and `mix lagrange.focus` (`coding-loop/FR-1891`), and trainq's cheap check (`packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex:99`). The one caller that waits is the mix of a loop host that builds nothing, `lagrange-mix` (`deployment/FR-1676`), which sends every mix command as `mix:SPEC`: on exit 75 it runs here only while the load is under the cores (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:238`), and 130 pins its load file high (`nofallback-1202`: fallback builds in each worktree wrote the wrong deps into the shared cache), so it waits. RESHER bridges this outside Lagrange with a host script on 130 that runs `format --check-formatted`, `credo --strict` and its cyrillic lint in a warm clone when 178 answers 75. This change makes that the platform's behaviour, so the bridge can go.

## Evidence

- 2026-12-10, prepush logs on 130 (`prepush-0c2949aa.log`, `prepush-1ad871ee.log`): every mix call printed
  "gate@178.172.172.255: Permission denied (publickey)", which the shim counts as busy, then "all 4 fallback slots of
  this host are taken" and "waited 7200 s for a seat of resher; stopped"; in `1ad871ee` the stopped call was
  `mix assets.build`, so the prepush ended as a missing-input red. A light gate there never reached the local run of
  this change, which starts on exit 75 only; `coding-loop/FR-2253` of `cut-the-prepush-wall-to-a-third` sends it here
  on a refused key too. Red `green-full` rows of those days: RESHER 7993-8832 s, Lagrange 7998-11929 s and one 83083 s.

## What Changes

- **A busy light gate runs in the warm checkout here (`deployment/FR-2022`).** On exit 75 before a seat took the run, a mix command other than `lagrange.loop`, `prepush` and `gatehouse.heavy` runs at once in REPO's warm checkout, `LAGRANGE_MIX_WARM/REPO` (default `$LAGRANGE_MIX_CACHE/warm/REPO`): under the checkout's lock, one local run per repository, a second waiting on it; the sent work tree checked out detached; `lagrange-mix-seat` running it at nice 19 with `LAGRANGE_MIX_RUN=local:PID` and `GATEHOUSE_LOCAL_ONLY=1`; the checkout back at its HEAD afterwards. Its output, exit, changed files, index, commit and verdict rows come back as a seat's do.
- **A local run that cannot start is no verdict.** No warm checkout, a `mix.lock` of the sent tree other than the warm checkout's, or a bundle the checkout cannot fetch: one line says why and the command waits for a seat as today.
- **Each verdict row names where it ran.** A row the shim appends to `gatehouse/verdicts.jsonl` carries `host`: the check host, or `local`. Local rows land in the same record as remote ones, so the events import and the loop's metrics count them alike.
- `lagrange-mix-seat` runs `LAGRANGE_MIX_SEAT_MIX` (default `mix`), so the local run uses the toolchain's mix, not the shim; the role installs it beside the shim on a host that builds nothing; the health pass leaves a `local:` beam out of its build alert.

## Non-Goals

- The callers that already overflow at once (above): unchanged.
- A heavy gate, and the loop's own VM (`lagrange.loop`): unchanged; they wait for a seat or fall back as before.
- Creating or refreshing the warm checkout: `make-the-warm-checkout-from-the-loops-seed`; a stale one is refused by its `mix.lock`.
- A nested `mix` the local run starts goes through the shim, as a fallback's does today.

## Also (lane lgwaste-1220, 2026-12-20)

- **Join a run of the same spec and tree (`deployment/FR-9363`).** Measured on 178: three `gatehouse.step readonly --format json` runs at tree `h:56e18c7406` ran at once on three RESHER seats for 8 to 21 minutes each. `lagrange-lane-gate` joins a precommit, prepush or step run of one tree and gate (`deployment/FR-447`), but keys a `mix:` gate by its own process id (`deployment/FR-1677`), so every `mix:` request takes a seat.
- **Run a compile-free command in place (`deployment/FR-9364`).** `readonly`, `format`, `test_integrity`, `task_ledger` and `gatehouse.openspec.task` need no compiled application, yet each takes a full seat and its compile.

## Also (lane lgwarm-1225, 2026-12-25)

- Run aaf8d938 waited from 02:47 to 03:51 for its `source_rules` step: 90 refusals, then `build:fallback` and "Compiling 6451 files (.ex)". No account of the loop host had a warm checkout, so `deployment/FR-2022` never ran there.

## Also (lane lginbox-1229, 2026-12-29)

- Run 6b3712bb lost a coder turn of 45 minutes: `mix format`, `mix gatehouse.step source_rules` and a focused test each ended with exit 124 behind held seats. Its slot held `_build/as-ACCOUNT/dev` copied while `_build/dev` had one empty application; `format` took that copy, found no plugin and went to a seat. `source_rules` names rule modules of the tree itself, which `deployment/FR-9364` sent to a seat even when built.
- **A wait in an agent's shell call ends before the call does (`deployment/FR-12263`).** The call's own limit killed the wait, and the kill gave the place up.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2022` (added); it narrows the wait of `deployment/FR-1676` for a light gate.
- `deployment`: `deployment/FR-9363` (added; the draft `admit-a-fallback-run-under-a-cpu-ceiling` now defers its `deployment/FR-1677` join rule to it) `deployment/FR-9364` (added) and `deployment/FR-12263` (added).

## Metric

- Light gates on 130 that waited for a seat while 178 answered 75: today every one (the bridge covers one RESHER gate). Target: none that has a warm checkout with the same `mix.lock`.
- Rows of `gatehouse/verdicts.jsonl` with `"host":"local"`: counted by the events import beside the remote ones.

## Impact

- `lagrange_host`: the `loop_host` role's `lagrange-mix`, `lagrange-mix-seat`, `lagrange-health-units` and `tasks/nobuild.yml`; `test/loop_host_mix_local_test.exs` (new) and the verdict-row assertion of `test/loop_host_mix_test.exs` (`testing/FR-1609/S3`), whose row now carries `host`.
