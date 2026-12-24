## 1. The scanner

- [ ] 1.1 Add `Lagrange.Storage.Scanner` with `Scanner.Fake` and the config read in `lagrange_storage`'s Config module (D2); write `assets/FR-025/S5` in `packages/lagrange_storage/test/lagrange/assets/scan_test.exs`; verify S5 and the package's suite; oracle: a scan called with no scanner configured raises and fails S5. {tier: standard}
- [ ] 1.2 Scan in `store_upload/4` after the media-type check and before the reserve (D1); write `assets/FR-025/S1` and `S2`; verify them; oracle: a scan placed after the reserve leaves a `:reserved` row and fails S2's no-row check.
- [ ] 1.3 Ping before `start_upload/4`, scan in `confirm_upload`, delete an infected object, fire and resolve the alert (D1, D3); write `assets/FR-025/S3` and `S4`; verify them; oracle: a confirm that skips the scan stores the infected asset and fails S4, and an upload that writes before the ping fails S3's nothing-written check.
- [ ] 1.4 Add `Scanner.Clamd` (`zINSTREAM`, `PING`) and test it against a socket stub that answers clamd's replies, including `INSTREAM size limit exceeded`; verify the adapter's tests; oracle: a chunk length written little-endian makes the stub answer an error and fails the clean case.

## 2. The role

- [ ] 2.1 Add `roles/antivirus` and its `roles.exs` entry for the tenant play, behind `lagrange_antivirus` (D4); render `freshclam.conf`'s one `DatabaseMirror` line from `lagrange_clamav_mirror` (default `database.clamav.net`, SCR-001); write `deployment/FR-299/S1`, `S3` and `S4` as a Molecule scenario run from `packages/lagrange_host/test/lagrange_host/antivirus_role_test.exs`; verify the three and `changed=0` on the second converge; oracle: a socket mode of `666` lets the other account connect and fails S1, and a template that keeps the distribution's `DatabaseMirror` line beside the new one leaves two lines and fails S4.
- [ ] 2.2 Add the alerting check for clamd's ping and signature age, and count `lagrange_antivirus_memory` in the preflight's budget (D4); write `deployment/FR-299/S2`; verify it; oracle: a check that reads only `systemctl is-active` misses a running clamd that no longer answers on its socket, and S2's variant that removes the socket stays silent.
- [ ] 2.3 Document the role and the scanner key in `packages/lagrange_host/usage-rules/hosts.md` and `lagrange_storage`'s README; verify `mix precommit`'s `package_surface` step passes. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate scan-uploads-with-an-antivirus-host-role --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
