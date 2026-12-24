## 1. Short chain reasons

- [ ] 1.1 Write `coding-loop/FR-422/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/chain_reason_test.exs` over `Watch.decide/2` with generated rows; all three are red on the base, which names every change and grows with the paths. Then rewrite `dependency_reason/3` by design D2 and make the digest and `on_wait` read it. Verify the test file and `watch_test.exs`. Oracle: a property over generated acyclic graphs of up to 200 changes holds every reason to the form `blocked by ROOT (+N)` with N the distinct count. {tokens: 30000} {tier: standard}

## 2. Decisions only

- [ ] 2.1 After 1.1, write `coding-loop/FR-421/S1` to `S4`, the modified `coding-loop/FR-233/S4` and `coding-loop/FR-392/S2` first in `packages/lagrange_loop/test/lagrange/loop/inbox_decisions_test.exs`; red on the base, where `wait` rows print. Then filter `entries/2`, add the root-blocker items and the draft's count, and the `Waiting:` and claim lines in `Status` by design D1. Verify the new test, `priority_hold_test.exs` and `status_test.exs`. Oracle: an `entries/2` that keeps `wait` rows fails S1; one without the reverse count fails S2. {tokens: 40000} {tier: standard}

## 3. One item per question and per cause

- [ ] 3.1 After 2.1, write the modified `coding-loop/FR-313/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/inbox_same_ask_test.exs`, which grades FR-313; red on the base, which keys on the task and lists the alert apart. Then change the key and the note by design D3. Verify that file. Oracle: an answer to task 1.1 that withdraws task 1.2's run fails S3. {tokens: 30000} {tier: standard}
- [ ] 3.2 After 3.1, write `coding-loop/FR-423/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/inbox_cause_test.exs`; red on the base. Then add the cause key and its `inbox show` members by designs D3 and D3a. Verify the test file. Oracle: a cause key that keeps the change name fails S1. {tokens: 30000} {tier: standard}

## 4. One line, JSON and the cap

- [ ] 4.1 Write `coding-loop/FR-424/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/inbox_lines_test.exs` with a fake `openspec` on PATH that prints 12 lines and exits 1; red on the base. Also write `S3`. Then add the item IDs of design D3a, the seven-field printer and the `invalid` item by design D4. Verify the test file and `preflight_test.exs`. Oracle: a printer that keeps newlines or prints the evidence fails the field-count assertion of S1. {tokens: 30000} {tier: standard}
- [ ] 4.2 After 4.1, write `coding-loop/FR-425/S1` to `S4` first in the same file; red on the base, where `--json` prints text and `show` is unknown. Then add `inbox show ID`, `inbox --json`, `--all`, `inbox_max_bytes` and the refused switches by designs D3a, D5 and D6. Verify the test file. Oracle: a cap applied after printing the line that passes it fails S4.s byte bound; a `show` that rebuilds the ID from the printed line fails S1. {tokens: 30000}

## 5. Reference and gates

- [ ] 5.1 Name `status` for waits, `inbox show ID` and `--all` in the orchestrator skill's loop reference (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/`). Verify `mix gatehouse.openspec.check` exits 0. {no-behavior: documentation of the command} {tokens: 10000} {tier: standard}
- [ ] 5.2 Run `mix lagrange.loop inbox | wc -c` and `inbox --json` on the loop host and record both in `docs/agents/measurements.md` as `MEASURED` against the 2026-11-14 baseline. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-the-inbox-to-decisions --strict`. Verify each exits 0. {no-behavior: measurement and gate runs} {tokens: 10000} {tier: standard}
