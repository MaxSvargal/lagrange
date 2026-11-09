## Why

The server's `mix prepush` at `fef32648` took 2577 s, 2351 s of it in `affected`, and about 10 of the last 22 server runs failed there, most of them reported only after 1500 to 3200 s (design.md, Context). The approved changes listed under Dependencies cut the Docker tier's bulk; what is left is work the gate repeats or waits for that cannot change its verdict, and a verdict that arrives long after it is known. Each speed-up here keeps the gate's catch rate: where a shortcut could miss a fault, a fallback or the periodic from-scratch run covers it.

## What Changes

- Each test of a multi-scenario Molecule file is keyed on its own scenario, roles reached by path count as reached, and an include that cannot be resolved keys the scenario over every role (`testing/FR-1120`).
- A container test such as the backups drill is keyed over the files its container mounts and the role files its script names, not the whole roles tree (`testing/FR-1121`).
- A scenario replays each converged play at most once to prove no change; a replay leaves only when another check catches its fault, and runs in the from-scratch run (`testing/FR-1122`). The `cohost` scenario loses two of its three replays.
- A gate's first blocking failure is printed and recorded at once, and container scenarios still waiting for a turn never start (`testing/FR-1123`).
- A package's lanes wait only for the build writers' work on that package and its dependencies, not for all of `boundary.packages` (`testing/FR-1124`).
- `boundary.packages` and `sobelow` skip a project whose input hash already passed (`testing/FR-1125`).
- Fixed sleeps and fixed-interval retries in the heavy-tier harness become readiness checks with a deadline (`testing/FR-1126`).
- Each Molecule stage and each step of a container drill records its start and end in the run's timing record (`testing/FR-1127`).
- A heavy-tier failure is classified before any retry; only a transient infrastructure failure is retried once, and a pass on retry is a flake event, never a pass in the store (`testing/FR-1128`).
- Molecule converges use SSH pipelining and one persistent connection, and gather facts only where a fact is read (`testing/FR-1129`).
- The backups drill's scratch clusters run on `tmpfs` with durability off, from a cluster created in the image, except one durability drill on the role's settings (`testing/FR-1130`).
- The periodic full run of `gates/FR-005` covers every Docker-tier file and runs from scratch: no baked image, no pre-created cluster, no fact cache, production SSH settings, every dropped replay (`testing/FR-1131`).

## Non-Goals

- Parallel Docker turns, the baked apt image, converge-once-verify-many and moving logic checks to render tests: `slim-the-docker-tier` owns them (`testing/FR-1094`, `FR-1090`, `FR-1089`, `FR-1091`, `FR-1092`).
- Ranking likely failures first and stopping new lanes inside one step: `speed-up-the-dev-loop` owns it (`testing/FR-1073`). This change adds the cross-step stop, the turn queue and the immediate report.
- Keying a single-scenario Molecule file and naming the scenarios a diff reaches: `testing/FR-1072` and `testing/FR-1005`.
- The unit-lane slowness of `loop_host_prepush_test.exs` and `loop_host_checkouts_test.exs`: `make-tests-fast-by-construction` (fixtures once, async by default, time ceiling).
- Mitogen. It stays a later option behind a toggle, off by default, and is not specified here.
- Changing the production host converge's SSH settings. The from-scratch run uses them, so the faster test settings are checked against them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1120` to `testing/FR-1131` (12 ids to claim).

## Impact

- `ops`: `ops/tiers.exs` and `Ops.TierLanes` (per-test scenario keys, container mount keys), `Ops.Gates` (per-package suite edges), `Ops.Gates.Runs.boundary_packages/2` (per-package report, hash skip), the backups drill test.
- `gatehouse`: the lane runner (cross-step stop, turn-queue exit, immediate report, heavy-tier retry classification), the `:sobelow` step (hash skip), the timing record.
- `lagrange_host`: `LagrangeHost.Molecule` (readiness wait, stage times, Ansible connection settings, fact cache), the cohost scenario's replays and `nodes.yml`, `priv/molecule/backups-scenario.sh` and `Dockerfile.backups`.
- `docs/agents/testing-runs.md` and `docs/agents/measurements.md`: the new behaviour and the before and after figures.

## Dependencies

Blocking, because a task reads what they have not shipped yet:

- `slim-the-docker-tier`: task 4.1 extends
  `LagrangeHost.MovedChecks` (its task 3.2), task 9.2 writes stage
  rows beside the waited time of `testing/FR-1093` (its task 5.2),
  and task 12.1 turns off its baked image and converge-once runs.
- `report-what-the-canary-and-molecule-keys-miss`: task 12.1 widens
  `gates/FR-005`, `mix lagrange.molecule_full` and
  `ops/test/molecule_full_test.exs` (its task 1.2).

Read but already on `main`, so not blocking:
`speed-up-the-dev-loop` (`Ops.TierLanes.scenarios/1` of
`testing/FR-1072`, the in-step stop and `GATEHOUSE_KEEP_GOING` of
`testing/FR-1073` in `Gatehouse.Tests.Lanes`),
`spend-fewer-heavy-runs` (`LagrangeHost.Molecule.Reach` of
`testing/FR-1005`), `keep-one-flake-ledger-and-owned-quarantines`
(`Gatehouse.Tests.Flake` of `testing/FR-1083`),
`keep-lanes-from-filling-the-disk` (`Gatehouse.Environment` of
`testing/FR-1059`) and `run-the-gate-steps-beside-the-suites`
(`stage_needs/2` in `ops/lib/gates.ex` of `testing/FR-1115`).
`make-tests-fast-by-construction` is not read: D7 copies the pause
shape of `testing/FR-1099`, not its code.

`spend-fewer-heavy-runs` task 1.3 (`testing/FR-1006`) rewrites the
same lane retry that task 9.3 gates for heavy tiers; whichever lands
second keeps the other's rule.
