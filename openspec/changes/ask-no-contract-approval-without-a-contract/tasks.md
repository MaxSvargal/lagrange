## 1. Tell the coder

- [x] 1.1 Write `coding-loop/FR-807/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/handoff_contract_test.exs` over change directories built in a temp dir; S1 is red on the base, which prints no contract line. Then add `Tasks.contract_state/2` and the two lines to `Handoff.build/5`. Oracle: a state that reads only `contract.yaml` prints `Contract: none` for S1 and misses `(skip_specs)`. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/handoff_contract_test.exs` green, S1 red on the base.

## 2. Refuse the ask

- [x] 2.1 After 1.1, write `coding-loop/FR-808/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/contract_ask_refused_test.exs`; S1 is red on the base, which parks the run. Then add the ask check before `park_kept/6`, record `ask_refused` and return the run to the coder with the reason. Oracle: a check that refuses any ask containing the word `contract` fails S3. A check that ignores `contract_state` refuses S2. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/contract_ask_refused_test.exs test/lagrange/loop/handoff_contract_test.exs` green.

## 3. Record the measurement

- [ ] 3.1 Add the change 217 figures (tasks 2.2 and 4.1, two asks, two orchestrator answers and two opus turns) to `docs/agents/measurements.md` as `MEASURED 2026-11-22`. Verify: the section is there. {tokens: 5000} {no-behavior: a measurement}
