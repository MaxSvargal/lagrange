## 1. Map

- [ ] 1.1 Add `coverage:` to the `openspec:` settings and a reader for the two-column map; verify a malformed row is a finding naming its line.
- [ ] 1.2 Count a row as a link in `ScenarioLinks` when `upstream_ids/1` of an upstream root holds its platform id; verify `verification/FR-1006/S1` and `S2`; oracle: with no `coverage:` setting, the product scenario is reported unlinked.

## 2. Broken rows

- [ ] 2.1 Fail a row whose platform id is retired or whose product scenario is gone; verify `verification/FR-1007/S1` and `S3`; oracle: restoring the retired fixture scenario clears S1's finding.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate prove-a-products-scenario-by-a-platform-test --strict`.
