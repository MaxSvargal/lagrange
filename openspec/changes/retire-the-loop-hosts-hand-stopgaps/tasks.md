## 1. Replace

- [ ] 1.1 {person: person/001-run-mix-host-converge-check-host.md} Run `mix host.converge --check --host loop` and read the diff for the AppArmor profile, `socat`, `docker-buildx-plugin` and the `phx_new` archive. Verify: the diff shows the role replacing each hand copy and nothing else unexpected. {no-behavior: a reviewed diff} {tier: standard}
- [ ] 1.2 {person: person/002-converge-then-remove-the-hand-etc.md} Converge, then remove the hand `/etc/apparmor.d/bwrap` and the hand `phx_new` archive where the role did not already. Verify: the probe's AppArmor, `socat`, `docker buildx` and `phx_new` rows are green for `dev1` and `dev2`, and no hand profile file remains under `/etc/apparmor.d`.
- [ ] 1.3 Run a second converge. Verify: it reports no change (idempotence).

## 2. Gates

- [x] 2.1 Run `openspec validate retire-the-loop-hosts-hand-stopgaps --strict`. Verify it exits 0. {no-behavior: gate run; no logic}
