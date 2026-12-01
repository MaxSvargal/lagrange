# SCR-001: `LagrangeTestKit.start/0` cannot start a platform product, so tasks 1.1 and 2.1 cannot reduce the helpers to it

Status: accepted with a modification

Recommended: `LagrangeTestKit.start/0` routes to `start_platform/1` when `config :lagrange_test_kit, LagrangeTestKit` names `platform: Product` (a new key, because `config :lagrange_test_kit, product:` already names the derived examples' product), and the helper options a config cannot hold (`after:`, `oban:` with computed queues) stay in the helper before `start()` or in a named module the config points to.

## Trigger

Signature: contradiction
Criterion: testing/FR-1636 (and testing/FR-1620, which defines `start/0` as `start/1` over the config)
Iterations affected: 1
Cost to date on this criterion: 0 tasks done; 1.1 and 2.1 are blocked

## Current text

> Each of `lagrange_kernel`, ... SHALL start ExUnit through `LagrangeTestKit.start/0` with its options in its `config/test.exs` (`testing/FR-1620`)
> `LagrangeTestKit.start/0` SHALL call `start/1` with the options of `config :lagrange_test_kit, LagrangeTestKit`. (`testing/FR-1620`)

## Why the loop cannot satisfy it

The seven helpers call `LagrangeTestKit.start_platform/1`, not `start/1`
(`packages/lagrange_billing/test/test_helper.exs:8`). `start_platform/1`
takes `product:`, runs `Lagrange.Platform.Suite.prepare/2` (connects the
repo as the product's role, builds the template with a closure, starts the
application and `Lagrange.Platform` with the fakes, runs the extensions'
reaper and sweeper), and only then calls `start/1`. `start/0` calls
`start/1` directly, so a helper reduced to `start()` never starts the
platform application: every platform test fails. A config file cannot hold
`build:` (a closure from `prepare/2`) or the `after:` function of
`lagrange_hosting`. The proposal's premise that the move is "a config move"
(design Evidence) holds only for a package with no product, such as
`lagrange_loop`.

## Fault layer

Spec

## Proposed replacement

> `LagrangeTestKit.start/0` SHALL call `start_platform/1` instead of `start/1` when the config names `platform:`, with the config's other keys as its options; otherwise `start/1` as before. Both then mount the derived suites (`testing/FR-1621`).

## Behavior change?

**YES**

`start/0` gains one branch in the kit (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex`); no existing config changes meaning.

## Blast radius

contained
Capabilities affected: testing (`FR-1620`, `FR-1636`)

## Downstream regeneration required

- [ ] specs/test-kit/spec.md of `use-the-kit-cases-without-a-product-case` (`FR-1620`)
- [ ] specs/test-kit/spec.md of this change (`FR-1636`, wording of S1 to S3)

## Alternatives considered

- Leave `start_platform/1` in each helper and call `LagrangeTestKit.Mounted.mount!/1` after it. Rejected as the requirement text, but it works today with no kit change and mounts the same suites; the orchestrator may choose it to unblock the tasks.
- Reuse the existing `product:` key for the platform product. Rejected: `Mounted` reads it as the derived examples' product.

## Decision

By: person (standing permission 13, orchestrator for Lagrange dev2)
Date: 2026-12-01
Rationale: accepted with a modification. Options a platform suite needs in code (`after:`, computed `oban:` queues, the `build:` closure of `prepare/2`) belong in the helper, not in a config file, so a `platform:` key would still leave code before `start()`. Instead `start_platform/1` mounts the derived suites after `start/1` exactly as `start/0` does, reading `derived:`, `reason:` and `app:` from `config :lagrange_test_kit, LagrangeTestKit`. The seven helpers keep `start_platform/1` with the options that need code; their settings that are data move to `config/test.exs`. `testing/FR-1620` stays as written; `testing/FR-1636` and its S1 GIVEN now name `start/0` or `start_platform/1`, and tasks 1.1 and 2.1 follow.
