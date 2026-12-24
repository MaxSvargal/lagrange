## 1. The profile

- [x] 1.1 Write `deployment/FR-415/S1` in `packages/lagrange_host/test/loop_browser_profile_test.exs` first (local play, `@moduletag :local_play`, `# protects:` header): it renders `loop-browser.j2` for homes `/home/dev1` and `/home/dev2` and asserts the attachment paths, one `userns,`, and no `/**`, `/home/*` or `/usr`. Then add `templates/loop-browser.j2` as design D2 shows. Verify S1 passes. Oracle: changing the attachment to `/home/*/...` or `/**` fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/loop-browser.j2 -- attachment changed to `/home/*/...`
  Caught-by: packages/lagrange_host/test/loop_browser_profile_test.exs -- the profile names each account's browser path and no other, and a second run changes nothing
- [x] 1.2 Add `tasks/apparmor_browser.yml` to role `loop_host` (resolve homes by `getent` for the owner and pool accounts, write the file when its hash changed, load it with `apparmor_parser -r -W` when changed or not loaded, assert it is loaded, read the browser back as each account per design D3) and include it from `tasks/main.yml` after the confinement profiles and before the repository tasks. Verify with the S1 test plus `mix precommit` in `packages/lagrange_host`. Oracle: dropping the loaded-in-kernel assertion makes the role test that stubs `apparmor_parser` and an empty profiles file fail.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/apparmor_browser.yml -- the loaded-in-kernel assertion replaced by `that: true`
  Caught-by: packages/lagrange_host/test/loop_browser_profile_test.exs -- a profile the kernel did not take stops the play
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/apparmor_browser.yml -- the sandbox read-back assertion replaced by `true`
  Caught-by: packages/lagrange_host/test/loop_browser_profile_test.exs -- a browser that cannot create its sandbox stops the play naming the account

## 2. Molecule

- [ ] 2.1 Write `deployment/FR-415/S2` in the `loop_host` molecule scenario (`test/fixtures/loop_host/molecule/**/verify.yml`) and tag it in `test/host_loop_molecule_test.exs`: a copy of `/usr/bin/unshare` at the browser path starts with `--user true` as `dev1`, the same copy elsewhere is denied, the sysctl reads 1, the second converge reports `changed=0`. Verify the scenario with the molecule test (`mix test packages/lagrange_host/test/host_loop_molecule_test.exs --include integration_docker`, 10-minute timeout, background only if the gate says so). Oracle: removing the profile makes the first assertion fail. {tier: standard}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate let-the-loop-browser-sandbox-under-apparmor --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
