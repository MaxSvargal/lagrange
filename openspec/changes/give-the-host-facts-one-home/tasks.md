## 1. The role

- [ ] 1.1 Add `roles/host_context` with the shared defaults and delete each copy; add the dependency to each reading role. Verify `deployment/FR-286/S1` and `deployment/FR-287/S1` in `test/host_context_test.exs`. Oracle: re-adding `lagrange_product` to `drift`'s defaults fails S1; deleting `drift`'s dependency fails S2.
- [ ] 1.2 Regenerate a product's site and converge staging; verify `changed=0` on the second run.

## 2. Gates

- [ ] 2.1 `mix precommit`, the `lagrange_host` suite and `mix openspec.check` green.
