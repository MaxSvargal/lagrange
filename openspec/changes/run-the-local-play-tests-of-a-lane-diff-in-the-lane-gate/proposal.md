## Why

The tests of `coding-loop/FR-771` (lane `lgroute-1128`, landed on main as b2fd13e1a) are in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs`, a `:local_play` module, and have never run. `~/lanes/lgroute-1128.md` (Open items 1) names the reason: the 178 `precommit-step:affected` passes `--exclude local_play`, and 130 may run no `mix test`. FR-771's task 2.1 stayed unticked and the change landed with its scenarios `S1` and `S2` unrun. The same holds for every lane that edits the lane-gate script, the loop host role or any `:local_play` test: 14 files `packages/lagrange_host/test/loop_host_lane_gate_*_test.exs` and their kind.

The rule is by design: `testing/FR-1188` holds `:local_play` back from every gate lane (`ops/tiers.exs:47-53`, `ops/test/gates/local_play_test.exs:93-110`), and `mix test.tiers` runs it when `packages/lagrange_host/priv/**` changed (`ops/tiers.exs:51`), which is a prepush a lane may not run. So a lane's diff to the lane-gate script is proven by no gate the lane can reach.

Open drafts and approved changes checked first: `stabilize-the-loop-and-main-gate` (the tag guard and the tier rule) and `run-the-sync-test-modules-async-and-split-the-long-poles` keep the tier out of the lane gate and do not route it; `heal-a-lane-gate-seat-whose-build-diverges` and `wait-for-a-lane-gate-seat-instead-of-refusing` add `:local_play` files of their own, which this draft would run. None offers a lane a run of those files.

## What Changes

- **`coding-loop/FR-1637`: the lane gate runs the `:local_play` files of a lane's diff, or says it did not.** `precommit-step:affected` of a lane whose diff holds `:local_play` test files, or changes `packages/lagrange_host/priv/**`, also runs those files with `--only local_play` through the tier lane of their package (`tier-local_play-host` and its kind), on a seat that can run `LagrangeHost.LocalPlay` in a container. A seat that cannot (a converged host refuses every play, `packages/lagrange_host/lib/lagrange_host/config.ex:8`) is skipped. When no seat can, the result line names each file as `local_play not run` and the lane's hand-back may not call those scenarios proven.
- **`deployment/FR-1621`: a Linux local-play seat judges the converge idempotence.** A check host offers one seat that is a Linux container without the `host-converged` marker (design D5), so `LagrangeHost.LocalPlay` runs there and `deployment/FR-457/S1` (a second converge changes nothing) is judged on Linux. Its seat report says `local_play: yes`; every converged seat says `no`. Evidence: FR-457/S1 failed on a macOS seat with `changed=15` and has never run on Linux (design.md, `## Evidence`, lgidem-1128).

## Non-Goals

- Running `:local_play` in the plain `mix test`, `test.affected` or `prepush` (`testing/FR-1188` stays).
- Running the whole tier of a package; the lane runs the files of its diff.
- Running anything on 130.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1637`, beside `coding-loop/FR-771`; it narrows `testing/FR-1188` for the lane gate only.
- `deployment`: adds `deployment/FR-1621`, beside `deployment/FR-457`.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Lanes landed with their `:local_play` scenarios unrun (lgroute-1128, 2026-11-28) | 1 known, FR-771 S1 and S2 | 0 unnamed |
| `:local_play` files of a lane's diff that a lane gate runs | 0 | all, or named as not run |
| Linux runs of `deployment/FR-457/S1` (second converge `changed=0`) | 0 (one macOS run, `changed=15`) | one per lane diff that touches `packages/lagrange_host/priv/**` |

## Impact

- `packages/gatehouse` (the affected step and the lane-gate result line), `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (the entry; a host file), `ops/tiers.exs`.
