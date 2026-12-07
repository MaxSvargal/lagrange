## Context

Rule 1 of Principle XIII and ADR 0012 decision 1 put code in the product
until a second product needs it. ADR 0013 softened that for generic
mechanisms: write them as packages from the first day, but keep them in
the product, marked incubating, until a second consumer appears. In
practice the incubating mark became the place generic mechanisms wait,
and the owner's 2026-10-22 ruling on declarations (a DSL is fine at its
first use when it is generic) already read the rule by genericity rather
than by count.

## D1. Ask what the part is, not who uses it

A count answers the wrong question. A sign-in link, an order's states, a
payment callback that is re-fetched, a reminder held as a job: each is
generic at its first use, and one product's discount rules are specific
however many products copy them. The test that separates them is the
classic separation of mechanism and policy, made concrete:

| Test | Passes | Fails |
|---|---|---|
| (a) Names no product concept | `Order`, `Line`, `Reservation` | `SalonBooking`, `ManifestCheckout` |
| (b) Mechanism, not policy | a `Fulfilment` behaviour a product implements | a function that decides a salon's cancellation fee |
| (c) A different product's use, stated | "Reelsberry sells a course through the same order" | "might be useful later" |
| (d) Ships with its first consumer and a contract suite | the package and the Axonn word that uses it, in one change | a package with no caller |

(d) keeps the half of "extract, don't invent" that was right: nothing is
built ahead of a real use.

## D2. Split, do not wait

A part that mixes the two is split. The mechanism moves at once and the
policy stays in the product, behind the behaviour. This is what makes
rule 7's copies rare: what two products would copy is usually the policy
around a mechanism, and that is theirs to keep.

## D3. Where a capability lives

Rule 9 states the placement D18 of Axonn's
`run-simple-projects-on-the-platform` made for one case: code an
exported application also runs goes into an open package both depend
on. As a principle it covers every product that generates applications
for its tenants. The platform package adds only what needs the
platform: tenancy, declared secrets, connections, screens.

## D4. The check

`verification/FR-058` keeps its shape. One more way to pass: one
consumer and a non-empty `Generic:` line. `Cost:` and `Escape hatch:`
stay required, so the review still sees what the package adds and how a
product drops below it. A `Generic:` line is not counted as a consumer.
Axonn's copy of the check (`apps/axonn/dev/mix_tasks/openspec_check/`)
changes the same way.

## Practices recorded with the rule

- Platform as a product: a capability has a contract (its behaviour), a
  version (rule 11 of the core), a deprecation window, and a contract
  suite consumers run (rule 5 of the core).
- Paved road with an escape hatch: the capability is the easy path, and
  a product can always drop below it (rule 4).
- Ports and adapters: providers (payment, sign-in, mail) are adapters of
  one behaviour, so a tenant connects the provider it has.
- Reversal is normal (rule 7): a capability no second product took is
  not a failure, and moving it back is an ordinary change.

## Risks / Trade-offs

- A wrong guess at (c) puts a product's shape on the platform. The
  `Generic:` line makes the guess visible at review, and rule 7 makes
  reversal ordinary.

## Forward review

### Related changes

- `openspec/adr/0012-shared-code-moves-down-by-consumers.md` and ADR
  0013: amended by the new ADR 0016.
- `sign-visitors-in-through-one-provider-behaviour`,
  `sell-through-one-order-core` and
  `offer-payments-and-sign-in-as-connections`: follow; each is the first
  use of the rule and carries a `Generic:` line.
- Axonn `run-simple-projects-on-the-platform`: its D7 and D21 rule 6 are
  restated in Axonn's own commit.

### Options

Two-way door: the rule is text plus one check, and rule 7 already makes
moving a capability back an ordinary change.
Rejected: keeping the count of consumers and lowering it to one, and
measuring genericity with a tool (Non-Goals).

### Load and time budget

None at runtime. `Gatehouse.OpenSpec.Consumers` reads one extra line per
proposal; the cost is below measurement.

### Complexity

One extra match for a `Generic:` line in a `## Consumers` section;
O(lines of the section).

### Resource bounds

None new. The rule adds a sentence to each proposal, not a file or a
process.

### Recursion and re-entry

The check is a pure function of the proposal text; running it twice gives
the same findings. The rule applies to itself: this change names no
product concept in its mechanism.

### Failure and degraded mode

A missing or empty `Generic:` line fails `verification/FR-058` with a
finding naming the proposal; nothing else is affected. A wrong genericity
judgment is caught at review and reversed under rule 7.

### Security and tenancy

n/a: a process rule and a text check with no data, tenant or credential
involved.

### Public interface

`verification/FR-058` accepts one consumer plus a non-empty `Generic:`
line; a `Generic:` bullet is not counted as a consumer
(`Gatehouse.OpenSpec.Consumers`). The `lagrange` schema's proposal
instruction and template, `openspec/config.yaml` and Principle XIII rules
1, 2, 7, 8 and 9 change in wording.

### Observability

The finding message from `verification/FR-058` names the proposal and the
missing `Generic:` or `Cost:` or `Escape hatch:` line; the `Generic:`
line is read at review.

### Second and third step

Each later capability (orders, sign-in, payments connections) is proposed
under the same four tests. A fourth product reads rule 9 to place code
its exported applications must also run.
