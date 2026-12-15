## MODIFIED Requirements

### Requirement: `platform/FR-105` — a product does not restate a dependency Lagrange declares

A product's `mix.exs` and `apps/*/mix.exs` SHALL NOT declare a dependency
that a Lagrange package declares for the product's runtime. The
`restated deps` gate step SHALL fail on such a dependency when either side
names it by `git:`, `github:`, `path:` or `override: true`, and SHALL report
it otherwise. Each finding SHALL name the file, the line, the dependency and
each package that declares it, and SHALL say to delete the line and to add
the app to `extra_applications` if the product calls it. A package's
dependency that is `optional: true`, that is limited by `only:` to
environments other than `:prod`, or that is another Lagrange package SHALL
NOT count. `mix lagrange.upgrade` SHALL run the same check against the new
ref's packages before it moves the pin, and SHALL stop with no file written
when the check fails. Once it has moved the pin, it SHALL refresh the
product's `mix.lock` for the dependencies the new ref's packages pin before
it runs the upgraders, and each entry of that lock for a dependency the
product's `mix.exs` files do not declare SHALL take the new ref's `mix.lock`
entry before `mix deps.update lagrange` and again before `mix deps.get`, except an entry that both locks hold from hex and the product's lock holds at a higher version, which SHALL stay (`platform/FR-108/S2`). The kernel's upgrade SHALL add the step to the
product's `precommit` gate.

#### Scenario: a restated pin fails and names the fix {#platform/FR-105/S1}
- **WHEN** an umbrella app's `mix.exs` declares `ex_sandbox` by `github:` and two Lagrange packages declare it
- **THEN** the finding names the file and line, `ex_sandbox`, both packages, the deleted line and `extra_applications`, and it blocks

#### Scenario: a restated hex range is reported {#platform/FR-105/S2}
- **WHEN** the product declares `jason` by a hex range that a Lagrange package also declares by a range
- **THEN** the finding is reported and does not block

#### Scenario: what does not reach the product is the product's {#platform/FR-105/S3}
- **WHEN** the product declares a Lagrange package, a package's test-only dependency, a package's optional dependency and a dependency no package declares
- **THEN** there is no finding

#### Scenario: the bump stops before the pin {#platform/FR-105/S4}
- **WHEN** the new ref's package pins a dependency the product also pins
- **THEN** `mix lagrange.upgrade` exits non-zero, prints the finding, and the product's `mix.exs`, `mix.lock` and sources are unchanged

#### Scenario: the bump gates the product {#platform/FR-105/S5}
- **WHEN** the kernel's upgrade runs on a product whose `.gatehouse.exs` has a `precommit` list
- **THEN** the list ends with the `restated deps` step, and a second run changes nothing

#### Scenario: a pin move refreshes the product's lock {#platform/FR-105/S6}
- **WHEN** the new ref's package pins a dependency at a ref other than the one the product's `mix.lock` holds
- **THEN** `mix lagrange.upgrade` runs `mix deps.get` after `mix deps.update lagrange`, the lock holds the new ref, and the upgraders run against it

#### Scenario: a dependency moved from hex to git keeps its children at Lagrange's versions {#platform/FR-105/S7}
- **WHEN** the new ref's package takes a dependency by `git:` that the product's `mix.lock` holds from hex, and a hex child of it has a newer release than the one the new ref's `mix.lock` holds
- **THEN** after `mix lagrange.upgrade` the product's `mix.lock` holds the dependency from git and the child at the new ref's version


#### Scenario: an undeclared dependency the product holds ahead keeps its version {#platform/FR-105/S8}
- **WHEN** the product's `mix.lock` holds `playwright_ex` 0.15.0 from hex as a child of a dependency it declares, its `mix.exs` files do not declare `playwright_ex`, and the new ref's `mix.lock` holds 0.9.0
- **THEN** after `mix lagrange.upgrade` the product's `mix.lock` still holds 0.15.0 and `mix deps.get` resolves
