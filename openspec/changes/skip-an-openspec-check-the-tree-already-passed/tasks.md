## 1. The two slow checks

- [ ] 1.1 Make `change files` list the open changes with one walk of `openspec/changes`, and the agent-approval part of `openspec.status.check` read only the `.openspec.yaml` files `Gatehouse.Base.changes/2` lists. Verify `verification/FR-1070/S1` to `S3` and `verification/FR-1009/S1` stay green. Oracle: a stray file in a change, an approval in the diff and an uncommitted approval are still found.

## 2. The verdict

- [ ] 2.1 Write `testing/FR-1172/S1` to `S3` first in `ops/test/openspec_check_verdict_test.exs`, red against the current task. Then record an `openspec.check` verdict on the tree, check build, fork and actor after a green run, return at once on a green one, and run every check under `--all`. Verify S1 to S3. Oracle: ignoring `--all` fails S3; skipping on a red verdict or dropping the check build from the key fails S2.
- [ ] 2.2 Give the `prepush` step `openspec.check --all` and `.githooks/pre-push` `mix openspec.check --all`; update `testing/FR-1112/S1` to `S4` to the new call. Verify S1 to S4.
- [ ] 2.3 Name the gate in `Gatehouse.Verdicts` and the push rule in `docs/agents/gates.md`.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check --all` and `openspec validate skip-an-openspec-check-the-tree-already-passed --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
