## 1. Pass

- [ ] 1.1 Delete the dead functions, each re-checked with `mix xref callers` and the canary. Verify: `mix lagrange.canary` passes for axonn and Reelsberry; `Lagrange.Secrets.secret_for/4` stays. {no-behavior: deletion of uncalled code}
- [ ] 1.2 Rewrite each test-only accessor's test to assert behaviour, then delete the accessor. Verify: the rewritten tests pass and fail when the attribute's value changes.
- [ ] 1.3 Internal-only functions get `@doc false` or the internal tier. Verify: `mix gatehouse.api` lists none of them as public. {no-behavior: visibility metadata}
- [ ] 1.4 Product-called functions get a `@doc` and a usage-rules line. Verify: `mix precommit` docs steps pass. {no-behavior: docs}
- [ ] 1.5 Rewrite the baselines with `--write`. Verify: `package_surface` reports no stale row and no `unused` row outside the internal tier. {no-behavior: baseline rows}
