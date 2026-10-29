## Why

`extract-app-hosting` moved `Lagrange.Hosting.*` into `lagrange_hosting` but
carried only the 31 unit tests that needed no axonn file and no hosting
table. About 78 more test files that grade `Lagrange.Hosting.*` subjects still
live in axonn, which holds them under `@held_until_ported
["packages/lagrange_hosting"]` in `ops/lib/product_tests.ex`. The hosting
package's behaviour should be graded by its own suite, so a product no
longer carries framework tests.

## What Changes

- Port those test files into `packages/lagrange_hosting/test/`, out of the
  `Axonn.*` test namespace, on `Lagrange.Platform.DataCase`,
  `LagrangeTestKit` and the package's own test support.
- Give the package's test database the hosting tables: one test-support
  migration generated from the hosting resources, in place of the
  standalone `hosting_projects` table the kernel's standalone host creates.
- Keep each test's subject keys. A scenario id that names an axonn spec
  (`routing/`, `sandbox/`, `agents/` ids no Lagrange spec holds) is dropped
  from the ported copy, as `extract-app-hosting` 2.1 did, and listed in the
  tasks.

## Non-Goals

- Moving hosting migrations into `priv/repo/migrations`. Products keep
  their hosting migration history; the test-support migration exists only
  for the package's suite.
- New requirements or spec edits. A key naming an id Lagrange's specs lack
  is listed, not invented.
- Deleting the axonn copies or the `@held_until_ported` entry: axonn does
  that at its next pin.
- Tests that exercise only product glue (Studio, design backend, an axonn
  module): they stay in axonn.

## Impact

`packages/lagrange_hosting/test/**`. axonn deletes the ported files and its
`@held_until_ported` entry when it pins this Lagrange.
