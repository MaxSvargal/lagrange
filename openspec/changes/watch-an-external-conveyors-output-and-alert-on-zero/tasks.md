## 0. Refine (draft from RESHER lane rsstand-1205, 2026-12-05)

- [ ] 0.1 Take the requirement ids (`mix gatehouse.openspec.id_next coding-loop --count 2`, `deployment --count 1`),
  write the spec deltas (output file, `output:` item, `output-stale:` item), `design.md` (where the file lives, how
  the collector maps a file to its unit) and `contract.yaml`. {no-behavior: refinement} {tokens: 15000}

## 1. The output item (target: a conveyor with 3 zero batches raises `output:` within one health pass)

- [ ] 1.1 Write the scenarios first in `packages/lagrange_loop/test/lagrange/loop/health_pass/output_test.exs`:
  3 zero batches raise; 2 do not; a zero window while the unit is active raises; a batch that produces clears;
  the item repeats at most hourly; a stale file raises `output-stale:`. All red on the base, which reads no output
  file. Then add `Lagrange.Loop.HealthPass.Output` beside the units pass. {after: 0.1} {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/output_test.exs` green on the check host.
  Fault-injection plan: (a) compare the zero streak with `>`: 3 zero batches raise nothing; (b) read the window
  from the first sample instead of the one an hour back: a conveyor that closed early in the window raises nothing;
  (c) drop the hourly repeat guard: the item is raised on every pass.
  Evidence for the thresholds: RESHER `screens/_tools/stand/health.py` `decide()` and its tests
  (`screens/_tools/stand/tests/test_health.py`), which encode the same rules for the 1C stand.

## 2. The collector (target: the health directory holds each product conveyor's file)

- [ ] 2.1 Teach `lagrange-health-units` to copy each product's declared output files into `/run/lagrange-health`
  and to record whether the named unit is active. {after: 1.1} {tokens: 10000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_health_test.exs` green on the check host.

## 3. Product adoption (RESHER, a separate product lane)

- [ ] 3.1 RESHER's `stand/health.py` writes the output file next to its own INCIDENT line; once the platform item is
  live, the orchestrator stops reading `supervisor-checks.log` for stand incidents. {after: 2.1}
  {no-behavior: product adoption} {tokens: 4000}
