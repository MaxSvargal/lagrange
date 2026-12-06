## Context

Risk texts D3 and D5 of lane lgready-1128 (`~/lanes/lgready-1128.md`, "Risks as draft texts").

## Decisions

- D1: the lock check is the lane gate's own shell (a stamp `deps/.lock-hash` written after a good fetch, compared with `git hash-object mix.lock`), the way the seat report already compares lock hashes (`lagrange-lane-gate:232-242`); it starts no Mix VM before the run.
- D2: a failed fetch is exit 75 (environment), not 1, so a seat's own fault is never a red of the lane.
- D3: the count reads only the top level of the host's temp directory (`/tmp/gl-*`), the run directories `Gatehouse.Tests.Lanes` makes (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:515`); the age is the oldest directory's mtime in hours.

## Evidence

- Code read on origin/main: `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/gate.ex:161` (no `Ready.check/2` with `:host`), `lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1200` (prepare and gate in one line), `lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1193` (the first line), `lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:232` (lock hash of the seat report), `lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/lanes.ex:515` (`gl-` run directories).
- REPORTED by lane lgready-1128, not re-read: loop gate log `65a9ed42-precommit-c8134a4.log` shows `route: check-178 refused the run (exit 1); running here` after the seat's lock mismatch; `/tmp/gl-*` on 130 counted 45 directories on 2026-11-28.
- Not measured: the check host's `/tmp/gl-*` count (the one-entry rule of lanes on 178); task 2.1 makes it readable.
