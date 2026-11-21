## 0. Tests first

- [ ] 0.1 Write `test/gatehouse/prepush_package_closure_test.exs` (app `gatehouse`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. Closure keys

- [ ] 1.1 `boundary.packages`, `packages_compile_alone` and `sobelow` run in a prepush only for packages whose closure hash has no green result (`gates/FR-074`).

## 2. Guards

- [ ] 2.1 A full run of the three steps runs once a day on main and records a key defect on any disagreement (`gates/FR-075`).
- [ ] 2.2 A `sobelow` failure caused by a missing network or an unwritable home is an environment red (`gates/FR-076`).
- [ ] 2.3 A prepush whose diff touches one package runs the three steps for it and its dependents only, at most 30% of today's median step time (`gates/FR-074`).
