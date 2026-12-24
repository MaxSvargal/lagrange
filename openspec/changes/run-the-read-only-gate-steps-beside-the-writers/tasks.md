## 1. Reads beside the writers

- [x] 1.1 Drop the writer wait from `fan_out/1`; add the `in_project` scan; verify `testing/FR-1117/S1`.
  Fault-injection: with `deps.unlock` back in process, `mix precommit --all` failed the guard in five of five runs, naming the project states.
  Caught-by: `ops/test/gates/gate_guard_test.exs`.

## 2. Gates

- [ ] 2.1 {no-behavior: gate} Run `mix precommit` and `mix openspec.check`; oracle: both report no finding. {tier: standard}

## 3. Measurement

- [x] 3.1 {no-behavior: measurement} Time `mix precommit --all` with readers after the writers and beside them on one machine; oracle: the second time is below the first with the same step results.
  Measured on the author's Mac, 2026-11-08, warm builds, `mix precommit --all`: readers after the writers 76, 84, 108 and 97 s (the machine was busy); beside them, with the guard and `deps.unlock` in a subprocess, 72, 53 and 49 s; all green. The spread is large, so the gain is about 30 s, not a precise figure. The subprocess start-up costs about 1 s and does not erase it.
