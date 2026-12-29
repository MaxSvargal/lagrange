## 1. Test and model

- [x] 1.1 Extend the stub restic in `packages/lagrange_host/test/backups_restic_locks_test.exs` with the `holder` field (`live` by default, `dead`), `unlock`, `list locks` and `cat lock`, and write `deployment/FR-411/S1` to `S4` first there; red with no helper. Update the "every restic step names its lock" test for the helper's `--no-lock` lines. Verify the new tests are red and the existing ones in the file stay green. Fault-injection plan: render the helper with `unlock --remove-all`; S4 fails and S2 loses the live lock. Oracle: a helper that unlocks nothing passes S2 and fails S1.
  Verify: `cd packages/lagrange_host && mix test test/backups_restic_locks_test.exs`: the four new tests are red on the base (no helper template to render), the eight existing ones stay green; `mix test --include local_play test/lagrange_status_test.exs` green, including the new `state=lock-cleared` case (the reader's signal pattern takes only ok and fail, so the line is ignored and the last ok or fail of the unit decides; no reader change was needed).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-restic-unlock.j2 -- the helper does not exist on the base, so no lock is ever cleared
  Caught-by: packages/lagrange_host/test/backups_restic_locks_test.exs -- "a lock whose holder is gone is cleared and named, then forget, prune and check run" (S1) and S2 to S4 fail at the render of the helper

## 2. Role

- [x] 2.1 Add `templates/product-restic-unlock.j2`, install it from `tasks/files.yml` beside the snapshot and prune scripts, and call it from `product-files-snapshot.j2` once and `product-files-prune.j2` before each locking step, by design D1 to D3. Verify S1 to S4 and the existing backups tests. Fault-injection plan: drop the failure branch so the helper ignores a failed unlock; S3 fails. Oracle: logging the line before the unlock result is known passes S1 and fails S3. Also check how the status reader treats `state=lock-cleared` (design open question) and add a case if it reports it as failed.
  Verify: `cd packages/lagrange_host && mix test test/backups_restic_locks_test.exs` (12 tests, S1 to S4 and the eight existing ones green); `mix test --include local_play test/lagrange_status_test.exs` (12 green, the reader already ignores `state=lock-cleared`: its pattern takes only ok and fail, so no reader change).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-restic-unlock.j2 -- `restic unlock --remove-all`, which widens removal to a live holder's lock
  Caught-by: packages/lagrange_host/test/backups_restic_locks_test.exs:273 -- "a lock whose holder is alive is kept, nothing is logged, and forget waits for it" (and :308 "no script widens the unlock")
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-restic-unlock.j2 -- the failure branch dropped, so a failed `restic unlock` is ignored
  Caught-by: packages/lagrange_host/test/backups_restic_locks_test.exs:287 -- "an unlock that fails stops the prune and the snapshot with the cause in the detail file"
- [x] 2.2 Extend `priv/ansible/molecule/backups/verify.yml`: the helper exists with mode 0755, and a second converge reports no change. Verify the molecule `backups` scenario passes. {no-behavior: converge-state check; the logic is graded by 1.1 and 2.1}
  Verify: `mix lagrange.molecule backups` was not run in this lane (needs the docker host); the verify tasks are linted by `mix precommit` (ansible_lint, role_render). The idempotence step of the scenario already asserts that a second converge changes nothing.

- [x] 2.3 Render `restic-unlock` (and `rehearsal-export`, which the list also lacked) in `priv/molecule/backups-scenario.sh`: the scenario's hand list missed the helper that `files-snapshot` now calls, so the container tier failed with exit 127 on main. Add a unit test that every script the role installs under `/usr/local/sbin` is in that list.
  Verify: `cd packages/lagrange_host && mix test test/backups_scenario_render_test.exs` (2 passed; the scenario's render test renders every listed template, including the two added). The container tier, 2026-11-16 on a workstation with free disk: `cd ops && mix test --only integration_docker test/platform/backups_container_test.exs:122:147:157` fails all three with `files_snapshot_exit=127` on the scenario of `bb645fdc5` and passes all three with this list, so the nightly failure was the list, not low disk.
  Fault-injection: packages/lagrange_host/priv/molecule/backups-scenario.sh -- `demo-restic-unlock` removed from the render list
  Caught-by: packages/lagrange_host/test/backups_scenario_render_test.exs -- "the molecule scenario renders every script the role installs under /usr/local/sbin"

## 3. Axonn

- [x] 3.1 {person: person/001-converge-axonn-and-confirm-files-prune.md} On the Axonn production host, converge the new role, run `axonn-backup-files-prune.service` once, and confirm `files-prune` reads ok in the status reader and `mix host.deploy` exits 0. Record the cleared lock's `signal=` line. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 2.1} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate clear-a-dead-holders-backup-lock --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verify: `mix precommit` exit 0 (green on tree 5f86e611ce16, passed on dev1); `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` clean (it names the spec-size cap of coding-loop and verification, both over on the base); `openspec validate clear-a-dead-holders-backup-lock --strict` valid.
