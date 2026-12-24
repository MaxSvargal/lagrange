## 1. Digest

- [ ] 1.1 Write `coding-loop/FR-178/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/digest_test.exs` over fixture run events and a fixture repository; red with no `Lagrange.Loop.Digest`. Then add `Digest.build/3` by design D1 and D2, the `digest` subcommand with `--person`, `--since` and `--json`, and its MCP tool. Verify S1 to S3 and the existing report tests. Fault-injection plan: compute the landed spend separately from `report`; S2's equality fails on a parked change's repair turns. Oracle: a digest that ignores the person filter passes S2 and S3 and fails S1. {tier: standard}
- [ ] 1.2 Write `coding-loop/FR-179/S1` and `S2` first in the same file; red with no `--sent`. Then add `--sent UNTIL`, the sent run event and the period start read from it by design D2. Verify S1 and S2. Fault-injection plan: start the period at the first `--sent` instead of the latest; S1's later digest starts too early once two sends are recorded in its companion case. Oracle: recording every `--sent` passes S1 and fails S2.

## 2. Host

- [ ] 2.1 Write `deployment/FR-246/S1` to `S5` first in `packages/lagrange_host/test/host_digest_test.exs` over a fixture host repository, two fixture tenants' rights files, a stubbed entry script that records the account it ran as, a fixed clock and a recording `command`; red with no `digest` role. Then add the `lagrange_digest` key, the `digest` role with its timer, service and the collector `/usr/local/libexec/lagrange-digest`, and the unprivileged account the command runs as, by design D3 to D5. Verify S1 to S5. Fault-injection plan: keep the day's sends in memory; S2's restart sends again. Oracle: marking a failed send as sent passes S1 to S3 and fails S4. {tier: standard}
- [ ] 2.2 {person: person/001-on-the-team-host-with-two.md} On the team host with two tenants and two persons, set `lagrange_digest` with a command that writes to a file, wait for one morning's run, and record each message's sections and the wall time of the collector as `MEASURED` in the design. Verify each person got one message. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 2.1} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-each-person-a-daily-digest --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
