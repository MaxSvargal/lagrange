# SCR-003: the platform accounts' sign-in has no member for a role

Status: accepted

Recommended: accept; with neither `sign_in_as:` nor `sign_in:` named the kits keep the `signed_in:` tag, as `verification/FR-060` describes.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: design D4 of `fit-the-test-kits-to-a-products-roles-and-members`; task 2.2
Iterations affected: 1 (lane/lgkits-1124, 2026-11-24)
Cost to date on this criterion: $0.00

## Current text

> `sign_in_as:` of the routes suite and journeys takes the helper as its
> default when the product names nothing.

> Take the product's `sign_in:` function and make it the default of
> `sign_in_as:` (D4)

## Why the loop cannot satisfy it

`sign_in_as:` is called with a conn and a role (`verification/FR-060/S6`). The
helper `Lagrange.TestKit.SignIn.sign_in/3` takes a conn and a member. A
product's own `sign_in:` function can make a member of a role, so it serves as
the default, and 2.2 does that. The platform accounts' session cannot: it
needs a `Lagrange.Accounts.User`, and the kit may not depend on the kernel's
fixtures that make one (`testing/FR-1088`). Taking it as the default when a
product names nothing would also drop the `signed_in:` tag that
`make-the-test-kits-catch-a-products-faults` keeps for a product that has not
moved (D6 there), and every such product's suite would fail.

## Fault layer

Plan

`testing/FR-1183` asks only that `sign_in_as:` accept the helper, which it
does. D4's sentence is wider than the requirement.

## Proposed replacement

> `sign_in_as:` of the routes suite and journeys takes the product's `sign_in:`
> function as its default, called with the conn and the role. When the product
> names neither, the routes suite emits the `signed_in:` tag and a journey's
> actor is only recorded, as before; the platform accounts' sign-in given a
> role raises naming the option to set.

## Behavior change?

**NO**

The requirement's scenarios are unchanged and pass.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] design.md (D4's sentence, by a person)

## Alternatives considered

- Make a member of a role inside the kit. Rejected: the kit would need the
  kernel's account fixtures in every product.
- Add a `member_for:` option. Rejected: a second name for `sign_in_as:`.

## Decision

Options:

- A. Accept: the product's `sign_in:` function is the default of `sign_in_as:`; with neither named the routes suite keeps the `signed_in:` tag and a journey's actor is only recorded; the platform sign-in given a role raises naming the option (recommended).
- B. Make a member of a role inside the kit (rejected above: every product would need the kernel's account fixtures).
- C. Add a `member_for:` option (rejected above: a second name for `sign_in_as:`).

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("apply the recommended option of each open question as the owner's decision"). Main already behaves so: `Lagrange.TestKit.SignIn.sign_in_as/0` is nil when neither option is set (`packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex:43`), and the platform sign-in given a role raises naming `sign_in_as:` (`packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex:58-62`). Design D4's sentence is replaced by the proposed text; no code or scenario changes.
