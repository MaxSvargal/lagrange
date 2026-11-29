## Context

The check host runs every lane's and train's gate in the seats of `lagrange-lane-gate`. A seat rule keeps one seat for light runs; heavy runs (prepush, step:NAME) are refused with 75 once they hold all seats but one. Clients retry. A main prove from the orchestrator's queue retried 3 times and gave up.

## Decisions

- **D1. One mark, one rule.** A waiting main prove writes `lane-gate-REPO-main-prove` (its pid and sha) under the claim lock. Every other claim refuses while that pid lives. The prove itself skips the light-seat rule and the detached queue, and waits for any free seat. A main prove is recognised from the commit alone: an attached prepush whose commit is the tip of the mirror's default branch. No flag is added.
- **D2. Superseded is the only way out.** The waiting loop and the watchdog compare the default branch tip with the prove's sha every poll. Once it moves on, the entry ends with 75 and the line "main moved on from SHA; this prove is superseded". A gone client still ends it with 129.
- **D3. The rerun time comes from the deadline.** The lane gate already computes the deadline of a run with a wall time. It passes the deadline less a sixth of the wall time (600 s of 3600) as `GATEHOUSE_RERUNS_UNTIL`. `Gatehouse.Tests.Lanes` starts no alone rerun at or after it. The failed lane keeps its status and prints one "not rerun alone" line per test.
- **D4. Only green verdicts are kept, keyed by the main tip.** A red can be load, so it is judged again. The main tip is in the key because a precommit selects tests against the base and a prepush judges against main.
- **D5. Warm seat by base.** After a run, the seat's clone is checked out at the bundle's base. A seat whose HEAD equals the new bundle's base therefore last ran a tree of that base, and its `_build` is closest.

## Evidence

- `~/orch/trainq/events.log:3299` to `:3303`: five HOTFIX-UNPROVEN rows at 08:44Z, each after 3 refusals.
- `~/orch/hotfix-lgmemport-1129.prepush.log`: "heavy gates hold 9 of 10 lane-gate seats of lagrange, one stays for light runs", seven step:affected holders and two prepushes.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1162`: the seat rule's refusal.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1156`: `retry_failures`, serial reruns with no time bound.
- `~/orch/lg178perf-1129.partb.md`: the 48 h measurement on the check host (journal "Consumed CPU time" per unit, 1125 seat runs, 2966 heavy units).

## Risks / Trade-offs

- [main moves faster than a prove runs] -> no hotfix main is proved; the next landing's own gate proves the tree that contains it, as a train's prepush does.
- [a kept green hides a flaky red] -> the same tree on the same main passed once; the full prepush still runs per landing.
- [the rerun time cuts a load flake short] -> the lane stays red with its failing test named; the run can be sent again.

## Open questions

- Should a waiting main prove also hold back precommits, or only heavy runs (recommended: all, one plain rule; precommits take seconds to retry)?
