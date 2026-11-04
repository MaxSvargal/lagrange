## 1. Transitions kit

- [ ] 1.1 After `take-test-code-out-of-lib`, move `Lagrange.Resource.Test.Transitions` from `test/support` into `lagrange_resource`'s `test_kit/`, keeping its module name and `use`; verify `testing/FR-1012/S1`; oracle: leaving the module in `test/support` fails S1's product build, and putting it in `lib` puts it in S1's release.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate ship-conformance-kits-with-dsl-packages --strict`.
