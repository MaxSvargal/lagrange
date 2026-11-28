## Why

The loops of 130.17.17.61 run their precommit and prepush on that host, at a
load of 26 on 16 cores (2026-11-20). A second host, 178.172.172.255 (32
cores, 62 GB), was set up as their check host: lane-gate seats for
`lagrange` and `resher`, mirrors fed from 130. Gatehouse already routes a
heavy run to the seat that finishes first (`testing/FR-1347`), and the
`loop_host` role already installs `lagrange-lane-gate` seats
(`deployment/FR-370`). The orchestrator still had to do these steps by hand:

1. The role asserts the owner account exists and names `mix host.person
   add`, which does not exist (`add-a-person-to-the-host` is open), so
   `gate` was made with `useradd` as root.
2. `bootstrap.sh` on a loop host runs `mix host.converge` without
   `lagrange_admin_verified`, so the `access` role never hardens sshd: 217
   and 178 kept root and password logins after their converge.
3. Nothing puts a client host's key into the check host's owner account:
   dev1 on 130 had no key at all, and 130's mirror forward key is a
   person's step (design D6 of the mirror change).
4. Each product names the check host as a seat in its committed
   `.gatehouse.exs` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`
   reads only that file), so adding a check host is a commit in every product.
5. A seat with no recorded duration for a kind is passed over by
   `Gatehouse.HeavyRun.Route.decide/4`, so a new check host takes no run
   until one of each kind is started on it by hand
   (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:34`).

## What Changes

- **A loop host converge hardens sshd (`deployment/FR-472`).** When the
  inventory's `ansible_user` of a `kind: :loop_host` is not `root`, the
  converge's own key login proves the replacement account, and
  `mix host.converge` passes `lagrange_admin_verified=true`.
- **A check host authorizes its clients (`deployment/FR-454`).**
  `lagrange_loop_gate_clients`, rows of `name` and a public `key`, are the
  owner's authorized keys with `restrict`; a key no row names is removed
  from the role's block.
- **A client host names its check hosts (`deployment/FR-455`).**
  `lagrange_loop_check_hosts`, rows of `host` (`user@address`) and `repos`,
  make the converge generate one client key, print its public half, forward
  each push to a named repository's mirror to the check host's mirror with
  that key, and write the host seats file naming each check host as a seat
  of each repository.
- **Gatehouse reads the host seats file (`testing/FR-1437`).** Seats in
  `/etc/lagrange/heavy-seats.exs` (or `GATEHOUSE_HEAVY_SEATS`) for the
  checkout's repository join those of `.gatehouse.exs`.
- **A seat with no duration is estimated (`testing/FR-1438`).** A remote
  seat with no duration for the kind takes the local seat's duration for
  it, so a new seat takes runs while it is faster to finish there.

## Impact

- `packages/lagrange_host`: `bootstrap.sh`, `mix host.converge`, the
  `loop_host` role (account keys, mirrors, a seats file).
- `packages/gatehouse`: `Gatehouse.HeavyRun.Remote.seats/1`,
  `Gatehouse.HeavyRun.Route.decide/4`.
- The host repositories of 130 and 178 replace their hand steps with rows.

## Non-Goals

- Creating accounts: `add-a-person-to-the-host` covers `mix host.person`.
- Choosing seats by anything but expected finish time.
