## 1. Contract

- [ ] 1.1 Add the `LagrangeTestKit.Law` behaviour and `use LagrangeTestKit.Laws, domains: [...]`, finding kits by behaviour and keying tests `law:<kit>:<module>/<law>`; verify `testing/FR-1010/S2`; oracle: a kit that raises while listing fails compilation naming it.

## 2. Transitions kit

- [ ] 2.1 After `take-test-code-out-of-lib`, move `Lagrange.Resource.Test.Transitions` into `lagrange_resource`'s `test_kit/` as the first kit, with the old `use` as an alias; verify `testing/FR-1010/S1` and `testing/FR-1012/S1`; oracle: the alias and the laws suite derive the same keys.

## 3. Form check

- [ ] 3.1 Classify a laws suite as a framework form, and report unwalked resources a kit returns laws for under a per-app ceiling; verify `testing/FR-1011/S1`; oracle: walking the new domain clears the finding.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate ship-conformance-kits-with-dsl-packages --strict`.
