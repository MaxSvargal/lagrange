## Why

A product's `contract.yaml` restates every member a mechanism option
adds to a resource. RESHER's `history: true` gives a resource
`archive`, `archived`, `unarchive` and `restore_version` (with its
`version_id` argument); `contact_info:`, `attachments:` and
`custom_fields:` give the `contact_info` and `custom_values` attributes
and the `attachments` relationship. The grader sees each as scope creep
unless the contract names it, so a lane stops and writes a spec change
request whose only content is that list. RESHER did this twice in one
week: change 09 SCR-004 (`WorkSchedule`, 5 members) and change 10
SCR-002 (`Organization`, 8 members, and the same for 11 more resources).
Both say the behaviour does not change; both say the better fix is a
grader that derives the members, and both chose the list because that
fix was out of a contract's reach.

MEASURED 2026-11-14 over RESHER's 115 contracts (`land-1114i`, open and
archived; 68,197 lines, 1,454 resource entries; method in design.md,
Evidence):

- 542 contract lines list a mechanism member today, and 140 comment
  lines explain which members a key adds and why they are not listed.
- 622 resource entries declare `archival: true`; 133 list `archive`.
  Listing the archival members on the other 489, as SCR-002 decided,
  adds about 3,400 lines (7 per resource).
- 2,543 lines list `id`, `inserted_at` and `updated_at`, which Ash adds
  to every resource.

That is about 3,200 lines of restatement today and about 6,600 once the
precedent spreads. Research had estimated 9,000 to 10,000; this count
does not confirm that figure, and the proposal rests on the measured
one.

## What Changes

- **A mechanism table** (`verification/FR-1278`). A product names one
  YAML file under `openspec: [ash_verify: [mechanisms:]]`. For each
  resource key and value it lists the members that key implies, in the
  contract's own vocabulary, each optionally under a `when:` condition
  on the same resource. When a resource declares the key, the grader
  grades each implied member as if the contract declared it: a missing
  one is remaining work, a present one is never creep. A member the
  contract states itself, or lists under `removed:`, is graded by the
  contract's statement.
- **The table is checked and restatement is reported**
  (`verification/FR-1279`). A malformed table, a member id outside the
  vocabulary, or a key that is both a mechanism key and unknown to the
  grader is exit 3. A contract member equal to the one its key implies
  is listed under `restated` in the grader's output and never fails, so
  a product can drop the lines from new contracts while approved
  contracts stay as they are.
- The `contract.yaml` template says that members a mechanism key
  implies are not listed.

## Overlap with other changes

- `verify-and-sync-a-products-richer-ash-contract` (approved, not
  built) adds `Gatehouse.OpenSpec.AshVerify.Implicit`
  (`verification/FR-1219`): ids a product answers are never creep, on
  every resource, whether or not anything declares them. This change is
  the conditional, graded half of the same idea: members follow from a
  declared key, and their absence is remaining work. It depends on that
  change for `removed:` (`verification/FR-1217`) and for relationships
  as facts (`verification/FR-1218`); without them an implied
  relationship cannot be graded. `Implicit` stays for what holds on
  every resource (`id`, timestamps, the tenancy attribute).
- `grade-a-products-process-in-gatehouse-openspec` grades a product key
  such as `paper_trail: true` against its Spark section
  (`verification/FR-991`). This change does not repeat that: a key may
  be both a product key (graded as itself) and a mechanism key (graded
  by its members).
- `derive-verification-from-declarations` derives tests from
  declarations; it does not touch what a contract must list. No overlap.
- `fit-the-test-kits-to-a-products-roles-and-members` is about test
  database roles and a sign-in helper. No overlap.
- `tighten-ratchets-and-produce-derived-files` stops committing derived
  doc tables. No overlap; the idea (a program derives, nobody writes) is
  the same.

## Non-Goals

- Dropping the listed `id`, `inserted_at` and `updated_at` lines from
  contracts. `verification/FR-1219` already makes them optional; a
  product's template is where it stops writing them.
- Rewriting approved contracts. They are read-only; `restated` lets
  them stand.
- Deriving members by reading what a Spark extension adds. No extension
  states it (`verify-and-sync-a-products-richer-ash-contract` design D3).
- A shipped table. Mechanisms are a product's; the package ships none.

## Metric

- Spec change requests whose only change is listing mechanism members:
  2 in RESHER's last week; target 0 after RESHER sets its table.
- Contract lines that list a mechanism member, in RESHER changes drafted
  after the table lands: 4.7 per resource with `archival: true` today
  (542 over the resources that list them); target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1278` (a declared mechanism key
  implies its members) and `verification/FR-1279` (the table is checked
  and restatement is reported).

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex`:
  the `mechanisms:` setting and the expansion before grading.
- A new `Gatehouse.OpenSpec.AshVerify.Mechanisms` (read, check, expand).
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/vocabulary.ex`:
  table keys are graded at the resource level.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/output.ex`:
  `derived` and `restated` in text and JSON.
- `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/templates/contract.yaml`.

## Consumers

- RESHER: `tools/gates/contract_verify.ex` grades today and knows no
  mechanism; the header of change 10's `contract.yaml` states the
  convention it cannot check. RESHER writes `openspec/mechanisms.yaml`
  for `paper_trail:`, `archival:`, `contact_info:`, `attachments:` and
  `custom_fields:` once it grades with the package
  (`verify-and-sync-a-products-richer-ash-contract` task 8.2).
- Axonn: its contracts list `tenant_id` 52 times beside 286
  `multitenancy:` lines (for example
  `openspec/changes/archive/2026-09-01-store-project-assets/contract.yaml`);
  one `multitenancy` row implies it. It uses no archival or paper trail
  mechanism today.

Cost: one module, one setting, two output lists, one template paragraph.
Escape hatch: leave `mechanisms:` unset and list members in the
contract as today; or state a member in the contract, which overrides
the table for that resource.
