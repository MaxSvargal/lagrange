## 1. Scope the collision

- [ ] 1.1 Write `verification/FR-1363/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ids_scope_test.exs` over a temporary repository with a base and a lane branch; S1 is red on the base, where the step fails. Then add the claimant scope of design D1 to `Gatehouse.OpenSpec.Ids` and the step mode in `ops/lib/gates.ex`. Oracle: a scope that ignores every collision present on the base passes S2. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/ids_scope_test.exs test/gatehouse/open_spec/ids_test.exs` green, S1 red on the base.

## 2. The guard for every actor

- [ ] 2.1 Write `verification/FR-1364/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/unreserved_ids_test.exs`, red on the base where the guard skips the base branch and a person. Then drop the actor test and the base skip of design D2. Oracle: dropping only the actor test leaves S1 green-skipped on the base branch. {tokens: 80000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/unreserved_ids_test.exs test/gatehouse/open_spec/id_reservation_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count the collisions that reached the Lagrange and RESHER base branches in the 14 days before and the lanes whose gate they failed, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate scope-an-id-collision-to-the-changes-that-made-it --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
