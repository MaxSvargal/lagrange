## Why

The production rehearsal (review 2026-12-19, test architecture section 6, lane L4) runs a real copy of the loop on the loop host and injects faults into it: a full disk (F4), exhausted Postgres connections (R7), a CPU storm (R5), a stopped checker (F12). Each fault must hit only the copy. Today the `loop_host` role (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:104-110`) has no account, filesystem, slice cap, database role or mirrors for such a copy, and making them by hand on 178 would leave a seat no converge can repeat or remove. The only image the role makes is the loop volume (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/loop_volume.yml:85-110`), which has no removal path and no quota.

## What Changes

- **The seat's account on its own filesystem (`deployment/FR-9356`).** With `lagrange_loop_rehearsal: present`, the `loop_host` role makes a sparse XFS image (`lagrange_loop_rehearsal_size_gb`, default 60) mounted with `prjquota` at `lagrange_loop_rehearsal_mount` (default `/srv/looprh`), the account `lagrange_loop_rehearsal_user` (default `looprh`) with its home there, a project quota on that home (`lagrange_loop_rehearsal_quota_gb`, default size less 2 G), its user unit directory, and lingering, so its timers are its own user units.
- **The seat's slice cap (`deployment/FR-9357`).** A system drop-in on the account's `user-UID.slice` sets `CPUQuota` and `MemoryMax` from vars (defaults `1600%`, `15%`); the converge refuses a memory cap not below `lagrange_loop_runs_memory_max`.
- **The seat's database and mirrors (`deployment/FR-9358`).** A Postgres login role named for the account with `CONNECTION LIMIT` 40 owns database `lagrange_loop_rh`; bare mirrors `lagrange` and `rhprod` under `/srv/git/rh` are owned by and writable only by the account.
- **Teardown (`deployment/FR-9359`).** `lagrange_loop_rehearsal: absent` removes the mirrors, the database and role, lingering, the account, the slice drop-in, the mount, its fstab line and the image.
- Every step acts only when the host differs, so a second converge changes nothing, and in check mode it names what it would change.

## Non-Goals

- `drill.exs`, the scratch product, the scripted CLI and the rehearsal run itself (lanes L5 to L7).
- Placing the seat's slice under the owner's `lagrange-runs.slice`: that slice belongs to the owner's user manager, and the seat runs its own; the cap sits on the seat's system slice with values below the runs slice.
- The inventory of 178, which lives outside this repository: the orchestrator sets `lagrange_loop_rehearsal: present` there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-9356` to `deployment/FR-9359` (added).

## Impact

- `lagrange_host`: the `loop_host` role's `tasks/main.yml`, a new `tasks/rehearsal_seat.yml`, `files/lagrange-rehearsal-seat` and defaults, and `packages/lagrange_host/test/loop_host_rehearsal_seat_test.exs`.
