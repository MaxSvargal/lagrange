## 1. The restore step

- [ ] 1.1 Write `deployment/FR-367/S4` first in `packages/lagrange_host/test/escrow_restore_render_test.exs`, reading `roles/escrow/tasks/restore.yml` and failing on any task that touches a key without `no_log`; red while the file does not exist. Then add `restore.yml` with `lagrange_escrow_restore_names`, the extract and the copy (D1). Verify S4. Oracle: a copy task left without `no_log` puts the key in a result and fails S4. {tokens: 30000} {tier: standard}
- [ ] 1.2 Write `deployment/FR-367/S1`, `S2` and `S3` first in `packages/lagrange_host/test/mail_escrow_restore_molecule_test.exs` under `:integration_docker`, over the `mail` scenario with a sops test key in `prepare.yml`; all three are red while the mail role always generates. Then include `restore.yml` in the mail role before key generation, with the names for its rows, and the fail-closed rule (D1, D2). Verify the three scenarios and a second converge with `changed=0`. Oracle: a role that generates when decryption fails lets S2 find a new key; a role that overwrites a present key with the escrow's fails S3's bytes check. {tokens: 80000} {tier: standard}

## 2. Docs

- [ ] 2.1 Document the restore rule and the failure message in `packages/lagrange_host/usage-rules/hosts.md` beside the mail role, and add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate restore-the-dkim-key-from-escrow-before-generating --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
