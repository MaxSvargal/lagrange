## Why

The domain suite already takes `skip:`, a map of action to reason
(`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:100`),
but the mount in `LagrangeTestKit.Mounted` passes it only `domain:`,
`product:` and `derive:`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex:74`). So a
package whose one action cannot be built drops the whole domain with
`domains: [except: [...]]`. In hotfix laws-1201d two actions of
`Lagrange.Hosting.Routing` (`CrawlerFile.put`, `PageSnapshot.capture`) failed
because the suite's start sets no `Lagrange.Hosting.Routing.Targets`, and the
domain went out with the derived tests of `CrawlerFile.read`,
`ProjectLabel.for_project` and `by_label` that passed. The kernel drops six
domains the same way, for a handful of actions each.

## What Changes

- `config :lagrange_test_kit, LagrangeTestKit, domain_skip:` names
  `{resource, action}` pairs, each with a reason, and the mount passes them as
  the domain suite's `skip:`, the way `matrix_skip:` reaches the access matrix.
- The packages that drop a domain for a few actions move to `domain_skip:`
  and `matrix_skip:` for those actions, and the domain returns to the mount:
  `Lagrange.Hosting.Routing` first, then each kernel domain whose causes the
  draft `make-the-derived-suites-pass-the-domains-the-platform-drops` lists
  per action.
- The platform laws rule (`ops/lib/gates/source_rules/platform_laws.ex`)
  accepts a skipped action only with a reason, as it does a dropped domain.

## Consumers

- Lagrange: `packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex`, the
  `config/test.exs` of `lagrange_hosting` and `lagrange_kernel`.
- RESHER: none until it mounts the derived suites.

Cost: one option in the mount, config rows per package.
Escape hatch: a domain may still be dropped whole with its reason.

## Impact

Test kit and package test config only. The derived tests of the actions
that pass come back, so coverage grows without new hand tests.
