## 1. Behaviour (`coding-loop/FR-2254`, `coding-loop/FR-2255`)

- [ ] 1.1 Write `coding-loop/FR-2254/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/batch_steer_test.exs` over the fixture repository; red on the base, where `hold A B C` is an unknown command shape. Then make `Lagrange.Loop.FileHold.hold/4` and `unhold/3` take a list, check every change before writing and commit every file at once, add `Lagrange.Loop.Priority.prepare_all/3`, `set_all/3` and `Lagrange.Loop.Steer.priorities/3` with the one-change functions as their one-element calls, and parse `CHANGE=N` pairs in `mix lagrange.loop priority` (design D1 to D3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/batch_steer_test.exs` and the `file_hold`, `priority` and `steer` tests green.
  Fault-injection: commit only the first named file in `FileHold.write/5`; S1 fails on the paths of the commit. Second: check only the first change in `FileHold.hold/4`; S2 fails, `nope` is not named.
  Caught-by: `coding-loop/FR-2254/S1`, `coding-loop/FR-2254/S2`.
- [ ] 1.2 Write `coding-loop/FR-2255/S1` and `S2` first in the same file over a bare shared remote and a detached loop-host clone; red on the base. Then add `Lagrange.Loop.Claims.claim_all/4` and `release_all/5` with `claim/4` and `release/5` as their one-element calls, and print one line per change from `mix lagrange.loop claim` and `release` (design D4, D5). {tokens: 30000} {tier: standard}
  Verify: the same test file and the `claim*` and `claims*` tests green.
  Fault-injection: drop the held-by-another precheck in `Claims.claim_all/4`; S2 fails, A's ref is pushed. Second: drop the held-by-another check in `Claims.release_all/5`; S2 fails, the plain release does not refuse.
  Caught-by: `coding-loop/FR-2255/S2`.
- [ ] 1.3 {no-behavior: usage text} Show `CHANGE...` and the pair form in the usage lines of `Lagrange.Loop.Commands`, which the MCP tools' descriptions read, and in the orchestrator skill's `references/tools.md`. {tokens: 5000} {tier: mechanical}
  Verify: `mix lagrange.loop help` lists the new lines.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate take-several-changes-in-one-steer-command --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}

## 3. Evidence

- [ ] 3.1 {no-behavior: record} After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, the wall time of one `hold` call naming 12 changes on the loop host, and the count of `index.lock` refusals of `hold` over 7 days; targets under 1 minute and 0. {tokens: 5000} {tier: mechanical}
