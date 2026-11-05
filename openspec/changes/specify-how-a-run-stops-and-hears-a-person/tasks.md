## 1. Link

- [ ] 1.1 Retag the cancellation tests to `engine/FR-564/S1`, `S2` and `engine/FR-565/S1` to `S3`; verify `mix gatehouse.step "scenario links"` reports them linked once the change archives.
- [ ] 1.2 Retag the tenant and thread tests to `engine/FR-566/S1` and `S2`, and write `S3` (a stopped flow run cancels its `parent: :cancel` children only); verify it fails with `cancel_child_runs/1` filtering no policy.
- [ ] 1.3 Retag the directive tests to `engine/FR-567/S1` and `S2`, and write `S3` (`take_pending/2` outside a transaction); verify it fails with the transaction check removed.

## 2. Close

- [ ] 2.1 Run `mix precommit` and `openspec validate specify-how-a-run-stops-and-hears-a-person --strict`.
