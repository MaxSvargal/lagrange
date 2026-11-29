## Context

A mirror that forwards holds `main` back until `green` equals it (`deployment/FR-443`). Green moves only by a proof (`deployment/FR-1527`, run by the check host that proves the mirror). If that proof never runs, green stays and the forward holds, silently.

## Decisions

- **D1. Declared owner, checked.** The owner is the check host named in the estate, not a guess from unit names on the mirror's host. The check reads that host's unit list over the existing check connection.
- **D2. Age only when main is ahead.** A green equal to `main` is fresh whatever its age; an idle repository must not fail.
- **D3. 36 hours.** The nightly proof (`lagrange-green-full.timer`) runs once a day; 36 h tolerates one missed night and names two.

## Evidence

- 2026-11-27 06:05Z on 130: `refs/heads/green` of `/srv/git/lagrange.git` is `d0d9980c1` of 2026-11-20, and `systemctl list-unit-files | grep green` prints nothing (read by the orchestrator's ask B4; host state, outside this repository).
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:32-51`: the hook holds main when `main` differs from `green`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml:11-26`: the converge removes the loop host's green path, service and timer units.
- `openspec/changes/prove-green-only-on-the-check-host/specs/deployment/spec.md` (`deployment/FR-1527`): names the check host's `lagrange-green` as the mover, with no check that it exists.

## Risks / Trade-offs

- [A repository that is quiet for days with main behind a failed proof] -> that is the case the check exists to name.
