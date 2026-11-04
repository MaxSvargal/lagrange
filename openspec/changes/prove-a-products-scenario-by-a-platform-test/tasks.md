## 1. Map

- [ ] 1.1 Add `coverage:` to the `openspec:` settings and a reader for the three-column map; verify a malformed row is a finding naming its line.
- [ ] 1.2 Count a row as a link in `ScenarioLinks` when its upstream test exists, carries the key and the upstream specs hold it; verify `verification/FR-1006/S1` and `S2`; oracle: with no `coverage:` setting, the product scenario is reported unlinked.

## 2. Broken rows

- [ ] 2.1 Fail a row whose test is missing, rekeyed, whose platform id is retired, or whose product scenario is gone; verify `verification/FR-1007/S1`, `S2` and `S3`; oracle: restoring the deleted fixture test clears S1's finding.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate prove-a-products-scenario-by-a-platform-test --strict`.
