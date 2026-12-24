## 1. Find the cause on dev1

- [ ] 1.1 On dev1, for each loop root (Lagrange, RESHER), read `git remote get-url origin`, whether the loop account can read the mirror and `lagrange-green-failed`, the marker's sha and age, the newest `green-full` rows of the verdict stream for the root, the newest `base_red`/`base_green` events and the open `red_base` items with their shas against `origin/green`. Name which of the three causes (an `origin` that is not a local directory, an unreadable mirror, a marker no pass removed) stopped the events since 2026-11-16, and record the reads under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. A fourth cause becomes an SCR before 2.1. Verify: the cause, the reads and the commands are written here. {tokens: 20000} {no-behavior: a measurement} {tier: standard}

## 2. The watch reads the verdict

- [ ] 2.1 After 1.1, change `coding-loop/FR-238/S1` and `S2` and write `S3` first in `packages/lagrange_loop/test/lagrange/loop/status_test.exs` with a stream file under `LAGRANGE_VERDICTS` in a temp dir; S3 is red on the base, which reads only the marker. Then read the newest `green-full` row for a commit on the base in `Status.red_main/1`, with the marker as fallback. Oracle: a reader that takes the newest row of any branch shows the red of another branch's row in S3 and is caught. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/status_test.exs` green.
- [ ] 2.2 After 2.1, change `coding-loop/FR-274/S1` to `S3` to stream rows and write `S4` first in `packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs` over a git mirror in a temp dir with `green` moved past the marker's sha; S4 is red on the base, which keeps the item. Then read the verdict in `Health.red/3` and treat a sha `green` has passed as green. Oracle: a close that compares the shas by equality keeps the item of S4 when `green` is a descendant. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_health_test.exs` green.
- [ ] 2.3 After 2.2, write `coding-loop/FR-747/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/base_unknown_test.exs`; S1 is red on the base, which records nothing. Then record `base_unknown` on a change of reason and show it in `status`. Oracle: an event recorded at every tick gives two events in S1 and is caught. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_unknown_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate record-the-base-verdict-the-watch-reads --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
