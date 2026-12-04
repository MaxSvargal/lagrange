## Why

`keep-the-core-compact` audited what belongs in the core: the rules, the
package inventory, the extension points, the product words and the
duplicates. It did not ask how the platform behaves when something goes
wrong for the people using a product built on Lagrange: a lost node, a
crashing extension, a leaked secret, a provider outage, a tenant who needs
one database back.

This change asks that. It runs quality-attribute scenarios in the ATAM
form (stimulus, environment, response measure) against the code, a STRIDE
pass over the tenant boundary, a read of the runtime architecture, a
check of each ADR against the tree, and the structural metrics no gate
computes yet. Each finding is ranked by harm to the people using
products, then by cost to the developers, and each fix is named as a
follow-up change.

The audit finds the data plane sound: object keys are derived per tenant,
webhook signatures are checked in constant time, sandbox egress fails
closed, migrations are gated for expand and contract, and engine stages
resume through leases. The weak points are the ones a person meets in a
bad hour: a secret that cannot be rotated without logging everyone out,
a password-reset mail that waits two hours after a node is lost
(`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:87`), one crashing
extension that can stop the whole platform (`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:37`), and no way
to restore one tenant's platform data
(`packages/lagrange_kernel/lib/lagrange/tenancy/export.ex:1-16`). The
evidence for each is in `design.md`.

## What Changes

- A design that records the scenarios with a verdict each, the STRIDE
  table, the runtime findings, the ADR drift table, the metrics, the
  ranked findings and the follow-up changes.
- Tasks for the operator decisions the findings need, for the checks the
  audit could not run, and for drafting each follow-up change.
- One addition to a follow-up already named by `keep-the-core-compact`
  (its task 4.1): the per-extension supervisor also bounds restarts and
  memory.

## Capabilities

### New Capabilities

None. The follow-ups add their own.

### Modified Capabilities

None. `skip_specs: true`: the change records findings and decisions.

## Impact

- Docs: none until a follow-up lands.
- Follow-ups reach kernel (secrets, supervision, Oban, export), resource
  (secrets, PubSub check), engine (events, tracing), model_access,
  hosting (credentials, sandbox databases), payments, storage, loop and
  gatehouse.
- Products: every product meets the rotation, job-rescue and supervision
  fixes. Axonn's managed tier meets the tenant-database ceiling.

## Non-Goals

- No code, test or gate is changed by this change.
- Nothing `keep-the-core-compact` found or decided is repeated: the
  rules, the inventory, the product words, the extension versioning, the
  engine's global handles, the Stripe clients, the clocks, the env
  readers, the health plugs, the upgraders, the salt and the layer moves.
- No load test, chaos test or outage drill is run. The scenarios are read
  from the code and the host roles.
- No edit in Axonn, Reelsberry or RESHER.

## Assumptions

- Measured at b6d648100 on `claude/architecture-audit`, which differs
  from `main` (4ed134ad5) only by the `keep-the-core-compact` files.
- `openspec/principles.md` is not present in this repository; only the
  template in `packages/gatehouse_openspec/priv/openspec/` exists. The
  operator's principles are taken from the brief: the user's experience
  first, a compact core with complexity at the ends, no workarounds and
  no duplication.
- ADRs 0002, 0005, 0006 and 0009 are not in `docs/adr/`; ADR 0010 cites
  0009.
- Product consumers are Axonn, Reelsberry and RESHER, as in
  `keep-the-core-compact`.
- A claim marked "inferred" was reasoned from the code and not run.

## Consumers

- Axonn: the tenant-database ceiling, the restore of one tenant and the
  hosting re-encryption.
- Reelsberry: if it stores model credentials without hosting, their
  re-encryption lives in a package it does not load (inferred, not
  checked in Reelsberry).
- RESHER: the kernel's secret rotation and job rescue.
