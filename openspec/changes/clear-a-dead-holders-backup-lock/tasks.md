## 1. Test and model

- [ ] 1.1 Extend the stub restic in `packages/lagrange_host/test/backups_restic_locks_test.exs` with the `holder` field (`live` by default, `dead`), `unlock`, `list locks` and `cat lock`, and write `deployment/FR-411/S1` to `S4` first there; red with no helper. Update the "every restic step names its lock" test for the helper's `--no-lock` lines. Verify the new tests are red and the existing ones in the file stay green. Fault-injection plan: render the helper with `unlock --remove-all`; S4 fails and S2 loses the live lock. Oracle: a helper that unlocks nothing passes S2 and fails S1.

## 2. Role

- [ ] 2.1 Add `templates/product-restic-unlock.j2`, install it from `tasks/files.yml` beside the snapshot and prune scripts, and call it from `product-files-snapshot.j2` once and `product-files-prune.j2` before each locking step, by design D1 to D3. Verify S1 to S4 and the existing backups tests. Fault-injection plan: drop the failure branch so the helper ignores a failed unlock; S3 fails. Oracle: logging the line before the unlock result is known passes S1 and fails S3. Also check how the status reader treats `state=lock-cleared` (design open question) and add a case if it reports it as failed.
- [ ] 2.2 Extend `priv/ansible/molecule/backups/verify.yml`: the helper exists with mode 0755, and a second converge reports no change. Verify the molecule `backups` scenario passes. {no-behavior: converge-state check; the logic is graded by 1.1 and 2.1}

## 3. Axonn

- [ ] 3.1 {person: person/001-converge-axonn-and-confirm-files-prune.md} On the Axonn production host, converge the new role, run `axonn-backup-files-prune.service` once, and confirm `files-prune` reads ok in the status reader and `mix host.deploy` exits 0. Record the cleared lock's `signal=` line. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 2.1}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate clear-a-dead-holders-backup-lock --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
