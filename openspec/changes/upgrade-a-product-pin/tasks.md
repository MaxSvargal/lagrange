## 1. Upgrade

- [ ] 1.1 `mix lagrange.upgrade <ref>`: rewrite the ref, update deps, run upgraders between the refs, run `precommit`, write the message file. Verify: test keyed `platform/FR-075/S1`; oracle: the fixture product's diff and message file.
- [ ] 1.2 `--dry-run` and `--json`. Verify: test keyed `platform/FR-075/S2`; oracle: no file changes.
- [ ] 1.3 Upgraders for the `Lagrange.Effects` rename, the derived extension keys and the package split. Verify: axonn's tree after the upgrader compiles against the new ref with no hand edit.
- [ ] 1.4 Usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
