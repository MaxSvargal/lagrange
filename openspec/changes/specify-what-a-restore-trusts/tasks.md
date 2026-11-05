## 1. Link

- [ ] 1.1 Retag the capture tests `hosting/FR-003/S1` and `S2`; verify `mix gatehouse.step "scenario links"` reports them linked once the change archives.
- [ ] 1.2 Retag the restore and refusal tests `hosting/FR-004/S1` to `S4`; verify the same way.
- [ ] 1.3 Retag the retention tests `hosting/FR-005/S1` to `S3`; verify the same way.
- [ ] 1.4 Retag the snapshot gate test `hosting/FR-006/S1`; verify the same way.

## 2. Close

- [ ] 2.1 Run `mix precommit` and `openspec validate specify-what-a-restore-trusts --strict`.
