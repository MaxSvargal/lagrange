## 1. Rows and command

- [ ] 1.1 Write `deployment/FR-238/S3` and `S4` first in `packages/lagrange_host/test/host_person_test.exs` over the fixture host repository; red with no `mix host.person`. Then add `LagrangeHost.Persons` (validation with the checks of `deployment/FR-244`, the person row, the rights rows in that change's format, the MCP lines of design D4) and `Mix.Tasks.Host.Person` `add` and `list`, committing `persons.yml` and `tenants.yml` alone and calling `host.converge -- --tags persons` and then `--tags loop_access` by design D3. Verify S3, S4 and the existing host tests. Fault-injection plan: accept a 2048-bit RSA key; S3 fails on that case. Oracle: writing the row before validation passes the exit-code assertion and fails S3's unchanged-repository assertion.

## 2. Role

- [ ] 2.1 Write `deployment/FR-238/S1`, `S2` and `S5` first as host scenarios in `packages/lagrange_host/test/host_person_converge_test.exs` against the container host the package's host tests use; red with no `persons` role. Then add the role by design D2 and D3, installing keys with the key options of `deployment/FR-244`, and the `AuthorizedKeysFile` path in `access`. Verify S1, S2 and S5, and that the operator's key still connects. Fault-injection plan: drop `restrict` from the key line; S2's forward succeeds and fails the test. Oracle: a user-owned key file passes S1 and fails S2's companion assertion that the account cannot write it.
- [ ] 2.2 Write `deployment/FR-239/S1` to `S3` first in the same file; red with no `remove`. Then add `remove` and the role's removal by design D3 and D5. Verify S1 to S3. Fault-injection plan: delete the account before ending its sessions; S1's live session survives. Oracle: removing the tenant's run events with the home passes the refusal assertions and fails S1's history assertion.

## 3. Drift

- [ ] 3.1 Write `deployment/FR-240/S1` to `S4` first in the same file; red with no person drift. Then add the check to the `drift` role, reading each tenant's unmatched owners from its loop's `status --json` through `lagrange-loop-enter`, and the line to `host.status`. Verify S1 to S4 and the existing drift tests. Fault-injection plan: compare names only, not keys; S1 reports no drift. Oracle: counting every rights-file entry as drift passes S1 and S2 and fails S3.
- [ ] 3.2 {person: person/001-on-the-team-host-add-one.md} On the team host, add one teammate, connect from Claude Code with the printed line, run `status` through MCP, then remove them. Verify each step and record the wall time of `add` as `MEASURED` in the design. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 3.1}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate add-a-person-to-the-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
