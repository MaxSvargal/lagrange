## 1. Slices

- [x] 1.1 Write `deployment/FR-294/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, its `systemd-run` stub recording `--slice`; red with no slice files and no `--slice`. Then add `tasks/slices.yml`, included from `tasks/account.yml`, with `templates/prepush.slice.j2` and `templates/app.slice-10-lagrange.conf.j2`, and `--slice=prepush.slice` in `files/lagrange-prepush`, by design D1 and D2. Verify S1, S2 and the other `loop_host_*` tests that converge an account; `deployment/FR-284/S3`'s quiet converge counts its own reloads, since the first converge now reloads for the slices too. Fault-injection: drop `--slice=prepush.slice` from `lagrange-prepush` / Caught-by: S2 (seen red before the flag was added). Fault-injection: write `CPUWeight=100` into `prepush.slice.j2` / Caught-by: S1 (run 2026-11-10). Fault-injection plan: name the slice `lagrange-prepush.slice` / Caught-by: S1's no-dash assertion.

## 2. Memory ceilings

- [x] 2.1 Write `deployment/FR-294/S3` first in the same file, for an owner with and without a repository marked prepush; red with no `Memory*` lines. Then add the four memory defaults sized by design D4 and the `MemoryHigh` and `MemoryMax` lines of both templates. Verify S3. Fault-injection: drop `MemoryMax` from `app.slice-10-lagrange.conf.j2` / Caught-by: both S3 tests (run 2026-11-10). Fault-injection plan: include `slices.yml` from `prepush.yml` instead of `account.yml` / Caught-by: S3's owner without a prepush repository.
- [ ] 2.2 {person: person/001-read-the-slices-on-the-dev-server.md} After the next converge of the dev server, read `systemctl --user show prepush.slice app.slice -p CPUWeight -p MemoryHigh -p MemoryMax` as the owner, the slice of a running `lagrange-prepush-*` unit, and the memory peak `journalctl --user -u 'lagrange-prepush-*'` logs for the last proofs, and record them as `MEASURED` in the design. {no-behavior: a recorded reading on the real host; the logic is graded by 1.1 and 2.1}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-the-main-proof-priority-on-a-loop-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
