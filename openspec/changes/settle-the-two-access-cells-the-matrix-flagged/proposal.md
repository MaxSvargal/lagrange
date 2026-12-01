## Why

The access matrix of `run-the-platform-domains-under-their-laws` found two
cells where `Ash.can?` and the real call disagree (the draft
`make-the-derived-suites-pass-the-domains-the-platform-drops` lists them):

- `Lagrange.Integrations.Connection.connections` for a member. The action
  takes a `tenant_id` argument
  (`packages/lagrange_kernel/lib/lagrange/integrations/connection.ex:192`),
  its own policy asks the product
  (`packages/lagrange_kernel/lib/lagrange/integrations/connection.ex:50`),
  and the read policy filters by the context's tenant
  (`packages/lagrange_kernel/lib/lagrange/integrations/connection.ex:47`).
  If the argument and the context can differ, a member could read another
  organization's connections.
- `Lagrange.Outbox.SignalReceipt.prune_expired` for a platform admin.
  The resource forbids everything but the scheduler
  (`packages/lagrange_kernel/lib/lagrange/outbox/signal_receipt.ex:26`), yet
  `Ash.can?` answers true for a platform admin, so an operator bypass reaches
  a destructive action the policy means only for AshOban.

Owner decision 2026-12-01: settle both now, priority 1, because either may
break tenant isolation or the policy's intent.

## What Changes

- A hand test per cell pins what must hold: a member of organization A
  passing B's `tenant_id` to `connections` gets none of B's rows, and a
  member of A gets A's; a platform admin's call of `prune_expired` is
  refused unless an approved requirement grants operators that action.
- A red test is the defect: the policy is fixed in this change, and the
  spec text it needs comes through an SCR. A green test means the kit's
  cell was wrong: the cell gets a `matrix_skip:` row with the test as its
  reason.

## Consumers

- Lagrange: `packages/lagrange_kernel` (`Connection`, `SignalReceipt`, their
  tests).
- RESHER: inherits the kernel's policies at its pin; a fixed policy reaches
  it on the next pin bump.

Cost: two hand tests, and a policy fix only if one is red.
Escape hatch: none needed; the tests only pin behaviour.

## Impact

Kernel tests; kernel policies only if a test shows a defect.
