## 1. The room rule and accounts as sign-ins (target: one account or two start alike, at the servers' room only)

- [ ] 1.1 Write `coding-loop/FR-1922/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_test.exs` and `coding-loop/FR-523/S1` in `packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs`, with fake `:load_reader` and `:ci_reader`; S1 and S2 are red on the base, which admits an idle machine and never asks a seat. Then add `Lagrange.Loop.Room`, make `Lagrange.Loop.LoadAdmission.admit?/2` ask it, drop `load_per_core` from the turn calls in `Lagrange.Loop.Runner` and `Lagrange.Loop.Reviewer`, add `room: :off` to the package's test config, and trim `packages/lagrange_loop/test/lagrange/loop/load_admission_aged_test.exs` to the publication read (design D1, D2, D4). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/load_admission_test.exs test/lagrange/loop/load_admission_steal_test.exs test/lagrange/loop/load_admission_aged_test.exs` green on the gate host.
  Fault-injection plan: (a) keep the start for a machine with no turn running: S1's first case starts; (b) compare the seats' load with 90 percent of one seat: S2 starts at load 58; (c) read the load without steal: FR-523/S1 waits at steal 0.5.
- [ ] 1.2 Write `coding-loop/FR-1923/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`; S1 is red on the base, where `turns: 1` lets one turn run per account. Then drop `turns` from `Lagrange.Loop.Accounts` (design D3). {after: 1.1} {tokens: 15000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/accounts_test.exs` green on the gate host.
  Fault-injection plan: (a) filter accounts at their `turns` again: S1 runs 1 and 2, not 5; (b) take a held account: S2 runs a turn on the first account.

## 2. Gates, host and archive

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids` and one 178 lane gate `step:affected`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 6000}
- [ ] 2.2 {person: person/001-drop-turns-from-the-account-rows.md} After 1.2 lands, a person drops `turns:` from the account rows on 130, converges and clears the stored limit; verify `mix lagrange.loop limits` prints the default and the host profile names no `turns`. {after: 2.1} {no-behavior: a host setting} {tokens: 2000}
- [ ] 2.3 After approval, write an `scr/` file on `keep-the-live-cluster` that retires `deployment/FR-375` and its `turns.yml`, and on archive drop the rows of `coding-loop/FR-412/S1`, `S3` and `coding-loop/FR-413/S1` from `ops/baselines/unlinked_scenarios.baseline` and retag the `coding-loop/FR-412/S2` test as `coding-loop/FR-1922/S1`. {after: 2.2} {no-behavior: spec bookkeeping} {tokens: 6000}
