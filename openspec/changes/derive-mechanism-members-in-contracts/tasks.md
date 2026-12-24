## 1. The table

- [ ] 1.1 Write `verification/FR-1279/S1`, `S2` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_mechanisms_table_test.exs`, with fixture tables under the test's tmp dir; red while `mechanisms:` is not a setting. Then add `Gatehouse.OpenSpec.AshVerify.Mechanisms` with `read/2` and its checks by design D1 and D5, the `mechanisms:` key in `AshVerify.settings/1` (default unset), the table keys in `Vocabulary.graded/0` at the resource level, and the `readonly:` note through `Gatehouse.Readonly`'s globs. Verify S1, S2 and S4 and the existing `ash_verify_settings_test.exs`. Fault-injection plan: accept any member kind; S1 fails on exit 0. Oracle: a check that reads only the first row passes S1 with a one-row table and fails a second malformed row added to S1. {tokens: 30000} {tier: standard}

## 2. Expansion

- [ ] 2.1 Write `verification/FR-1278/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_mechanisms_test.exs`, with a fixture domain whose resources hold two, three or no `archival` actions and no update action; red while nothing expands. Then add `Mechanisms.expand/3` by design D2 and D3 (one pass, conditions on declared claims and DSL facts, contract and `removed:` first), call it in `AshVerify.evaluate/5` before `Claims` grading and before `Creep.measure/4`, and tag derived claims with `derived_from`. Verify S1 to S5, `ash_verify_claims_test.exs` and `ash_verify_test.exs`. Fault-injection plan: append derived claims after the contract's without dropping the stated ids; S4 fails on `archive` graded twice. Second: evaluate `when:` on derived members too; S3 fails when a fixture row derives an update action. Oracle: an expansion that only removes derived ids from creep (the `Implicit` behaviour) passes S2 and fails S1. {tokens: 40000} {tier: standard}

## 3. Output and restatement

- [ ] 3.1 Write `verification/FR-1279/S3` first in `ash_verify_mechanisms_table_test.exs`; red while no `restated` list exists. Then compute `restated` in `Mechanisms` by design D4 and add `derived` and `restated` to text and JSON in `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/output.ex` by design D6. Verify S3 and `ash_verify_test.exs`'s JSON key test. Fault-injection plan: count a restated entry as creep; S3 fails on exit 2. Oracle: comparing entries by name only passes S3 and fails a row added to S3 where the contract's `archive` has another type. {tokens: 20000} {tier: standard}

## 4. Template and docs

- [ ] 4.1 Add one paragraph to `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/templates/contract.yaml` (members a mechanism key implies are not listed; the table is named under `mechanisms:`), and the `mechanisms:` setting with a two-row example to the package README's `ash_verify` section. Verify by reading both against `Mechanisms.read/2`'s checks. {no-behavior: template and README text only} {tokens: 8000} {tier: standard}

## 5. Consumers

- [ ] 5.1 RESHER, after it grades with the package: write `openspec/mechanisms.yaml` with rows for `paper_trail:`, `archival:`, `contact_info:`, `attachments:` and `custom_fields:` as change 10 SCR-002 lists the members, add it to `readonly:`, and set `mechanisms:`. Verify every open RESHER change grades with the exit code it had, `restated` lists the members SCR-002 and change 09 SCR-004 added, and `mix prepush` in RESHER passes. {no-behavior: product table and settings} {tokens: 25000} {tier: standard}
- [ ] 5.2 Axonn: add a `multitenancy` row implying `tenant_id` and set `mechanisms:`. Verify each open Axonn change grades with its previous exit code and `mix prepush` in Axonn passes. {no-behavior: product table and settings} {tokens: 10000}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate derive-mechanism-members-in-contracts --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
