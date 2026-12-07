# ADR 0016: Generic code is a platform capability from its first use

- **Status:** accepted
- **Date:** 2026-12-07
- **Decided by:** the owner, in chat on 2026-12-07 (translated): "Not
  when a second product appears, but when a part is clearly generic and
  belongs on the platform as a capability, and products use the
  platform's shared mechanisms for their own implementations."
- **Produced by:** `put-generic-parts-on-the-platform`
- **Amends:** ADR 0012 decisions 1, 2 and 4; ADR 0013 decisions 2 and 3.

## Context

ADR 0012 moved code to a capability package when a second product needed
it. ADR 0013 let a generic mechanism be a package from its first day but
kept it in the product, incubating, until that second product came. Both
measure use, not shape. Mechanisms every product built on the platform
needs in one shape (visitor sign-in, orders, payments, reminders) waited
in their first product while tenants built their own.

## Decision

1. **A generic part is a platform capability from its first use**
   (Principle XIII rule 1). Generic means: it names no product concept;
   it is mechanism, with policy arriving as a behaviour, callback or
   declared value; a different product's use is stated; and it ships with
   its first consumer and a contract suite. A mixed part is split.
2. **Incubation is for unclear shape only.** ADR 0013's incubating
   package remains for a part whose generality is not yet clear. One that
   passes the tests moves to the platform when it is written.
3. **A declaration may come at its first use when it is generic.** ADR
   0012 decision 2 ("three uses") becomes a review question, as the
   owner ruled on 2026-10-22.
4. **Code an exported application runs is an open package** (Principle
   XIII rule 9), taken by the platform package and the application at one
   version.
5. **Unchanged:** products never name each other (ADR 0012 decision 3);
   the check is at the proposal (`verification/FR-058`, which now also
   passes one consumer and a `Generic:` line).

## Consequences

- Tenants and products build features on one mechanism and get its fixes
  by a version bump.
- The platform grows faster, so reversal stays ordinary (rule 7): a
  capability no second product takes may move back.
- Review carries the judgement: the `Generic:` line makes the claim
  visible.
