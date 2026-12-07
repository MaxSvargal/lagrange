## Why

Principle XIII rule 1 moves code to the platform only when a second
product needs it (`verification/FR-058` in
`packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex:75`,
`openspec/adr/0012-shared-code-moves-down-by-consumers.md:22` decision 1). That asks
how many products use a part, not what the part is. A generic mechanism
waits in its first product until a second one appears: the product's
names reach into it, the move becomes a rewrite (the reason ADR 0013 let
generic code incubate), and every tenant of the platform that needs the
same mechanism builds its own. The owner, on 2026-12-07 (translated):
"Fix the rule. Not when a second product appears, but when a part is
clearly generic and belongs on the platform as a capability, and
products use the platform's shared mechanisms for their own
implementations."

The case that raised it: Axonn's site manifests need visitor sign-in,
orders, payments and reminders. Each is a mechanism any product built on
the platform needs in the same shape, and each would otherwise be
written in Axonn and copied by the next product.

## What Changes

- **Rule 1 becomes "Generic is platform".** A part goes to the platform
  as a capability when it passes four tests: it names no concept of one
  product; it is mechanism, not policy, with what differs arriving as a
  behaviour, callback or declared value; a different product could use it
  unchanged, and the proposal says how; and it ships with its first
  consumer and the contract suite every implementation runs. A part that
  mixes mechanism and policy is split. A part whose shape is unclear
  still incubates.
- **Rule 9, "A capability lives where its callers run".** A capability an
  application that leaves the platform must also run (a generated or
  exported application) is an open package with no platform dependency,
  which the platform package and the application take at one version.
- **Rules 2, 7 and 8 follow.** Rule 2 counts named consumers, not two.
  Rule 7 allows copies of product-shaped code only; generic code moves.
  Rule 8 no longer calls the product "the second consumer rule 1 waits
  for".
- **The check follows** (`verification/FR-058`): a `## Consumers` section
  passes with one consumer and a `Generic:` line naming a different
  product's use, as it passes with two consumers. `Cost:` and
  `Escape hatch:` stay required.
- **ADR 0016** records the decision and amends ADR 0012 (decisions 1, 2
  and 4) and ADR 0013 (decisions 2 and 3). A declaration (a DSL entity) is
  allowed at its first use when it is generic, as the owner ruled on
  2026-10-22.
- **Every statement of the rule follows:** the schema's proposal
  instruction and template, `openspec/config.yaml`, the core's rule 6 in
  `docs/agents/conventions.md`, and Axonn's own copy of the check.

## Non-Goals

- Measuring genericity by a tool. The four tests are judged at review;
  the check only asks that the `Generic:` line exists and is not empty.
  A tool that flags a product's module names in a package already exists
  (`platform/FR-255`).
- Moving any code. The capabilities this rule lets the platform take
  (visitor sign-in, orders and payments) are their own drafts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-058` accepts one consumer with a
  `Generic:` line.

## Impact

- `packages/gatehouse_openspec`: `principles.md`, the `lagrange` schema's
  proposal instruction and template, `Gatehouse.OpenSpec.Consumers` and
  its test.
- `openspec/adr/0016-generic-code-is-a-platform-capability.md`, and the
  `Amended by:` lines of ADR 0012 and 0013.
- `openspec/config.yaml`, `docs/agents/conventions.md`.
- Axonn: `apps/axonn/dev/mix_tasks/openspec_check/consumers.ex` and its
  test, `openspec/config.yaml`, `docs/agents/conventions.md`, and the
  parent change's D7 and D21 rule 6, in its own commit.
