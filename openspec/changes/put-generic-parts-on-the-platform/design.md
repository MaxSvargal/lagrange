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

- `extend-the-platform-never-copy-it`: extends it; that change sends a
  product to an extension point instead of a copy, this one sends a
  generic part to the platform at its first use.
- `sell-through-one-order-core`, `sign-visitors-in-through-one-provider-behaviour`,
  `offer-payments-and-sign-in-as-connections`: the first proposals that
  pass `verification/FR-058` by a `Generic:` line or depend on rule 9.

### Options

Two-way door: a principle text, an ADR and one more pass branch in
`Gatehouse.OpenSpec.Consumers`; reverting is restoring the text and
deleting the branch, and no stored data or interface depends on it.

### Load and time budget

One more regex over a proposal's `## Consumers` section per change the
check reads; no measurable cost in `openspec.check`.

### Complexity

O(changes) proposals read, as before; 1 changed module and its test.

### Resource bounds

n/a: no process, file or connection is started.

### Recursion and re-entry

n/a: the check reads proposals and starts no commit or gate.

### Failure and degraded mode

A proposal with one consumer and no or an empty `Generic:` line fails
`verification/FR-058` as it does today; every other proposal is judged
unchanged.

### Security and tenancy

n/a: a review rule; no secret, tenant data or trust boundary is touched.

### Public interface

A proposal's `## Consumers` may carry `Generic:`. Proposals with two
consumers pass as before; `Cost:` and `Escape hatch:` stay required.

### Observability

The `verification/FR-058` finding in `openspec.check` names the change
whose `Generic:` line is missing or empty.

### Second and third step

The order, sign-in and connection capabilities above move to the
platform at their first use. At 10x products, a `Generic:` line that no
second product ever took is reversed under rule 7.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex:75`,
`openspec/adr/0012-shared-code-moves-down-by-consumers.md:22`.
