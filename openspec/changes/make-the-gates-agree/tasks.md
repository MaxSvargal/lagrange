## 1. One writer per lock (ship now)

- [x] 1.1 Add the lock-to-writer table to `Gatehouse.DepsAudit`, read every tracked `mix.lock` with a `mix.exs` beside it, and name the lock and its writer in each finding; verify `testing/FR-941/S1`, `S2` and `testing/FR-938/S1`'s fix line; oracle: a fixture advisory in `docker/sandbox-prewarm/mix.lock` that the audit on `main` passes.
- [ ] 1.2 Add `--update <package>` to `mix lagrange_gen.prewarm.lock`; verify `testing/FR-938/S1` end to end with Docker; oracle: after the printed line, `prewarm_lock` passes and the lock keeps `[:mix]` on every hex entry.
  Open: `--update` is built and tested against a stub runtime; the end-to-end run needs Docker, which this window forbids.

## 2. Updates that keep the prebuilt lock in step

- [x] 2.1 Run the prebuilt writer after `Gatehouse.Maintain`'s `deps.update`; verify `testing/FR-938/S2`; oracle: the maintenance commit's tree passes `prewarm_lock`.
- [ ] 2.2 Carry shared versions in `mix lagrange.upgrade`, then rewrite the prebuilt lock; verify `platform/FR-108/S1`–`S3`; oracle: a fixture product at ecto 3.14.2 upgraded to a fixture ref at 3.14.3.

- [ ] 2.3 Add `generated:` to `.gatehouse.exs` and the `generated` step, and move `prewarm_lock` and the codemap check into its rows; verify `testing/FR-1007/S1` to `S3` over a fixture project with a fake writer; oracle: on `main` a fixture project's hand-edited generated file with no per-file check passes `mix precommit`.

## 3. Static steps stay independent

- [ ] 3.1 Add the edge check to `mix gates.check`; verify `testing/FR-939/S2`, then `testing/FR-939/S1` over Lagrange's own prepush list with two injected static failures; oracle: the check fails on a list with one added `needs:` edge.

## 4. The hook reads the record

- [ ] 4.1 Record `prepush<TAB>commit<TAB>tree` on a full clean pass, and add `mix gatehouse.passed`; verify `testing/FR-940/S3`; oracle: a dirty tracked file leaves no row.
- [ ] 4.2 Switch `.githooks/pre-push` to `mix gatehouse.passed prepush <sha>` and drop the keepalive note from `docs/agents/gates.md`; verify `testing/FR-940/S1` and `S2` in a scratch repository; oracle: the hook on an unrecorded head exits 1 naming `mix prepush` and spawns no `mix test`.

## 5. Fallback, only if 4 cannot land

- [ ] 5.1 Have `mix gatehouse.githooks` set `core.sshCommand` with `ServerAliveInterval=20 ServerAliveCountMax=200` when the checkout has none; verify `git config core.sshCommand` after install, and that an existing value is left alone. Skip and delete this task when 4.2 lands.

## 6. Consumers

- [ ] 6.1 Hand Axonn the removal of `sandbox.prewarm_audit` and its gate row as a change in Axonn's tree; verify Axonn's `mix prepush` after its pin bump reports the prewarm lock's advisories through `deps.audit` alone.
