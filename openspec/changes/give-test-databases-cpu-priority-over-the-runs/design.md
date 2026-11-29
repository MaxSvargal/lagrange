## Context

`slices.yml` writes the account's slice files (`heavy.slice`, `prepush.slice`, `app.slice.d/10-lagrange.conf`)
and reloads the user manager on a change. The test containers of a rootless docker run in the user manager's
`user.slice`, which no file of the role sets.

## Decisions

### D1 a drop-in on user.slice, from one inventory key

`user.slice.d/10-lagrange.conf` holds `[Slice]` and `CPUWeight={{ lagrange_loop_container_cpu_weight }}`, written
by the same loop of `slices.yml` as the other slice files, so one reload covers all. The default 2000 is twice
`heavy.slice`'s 1000. The file is written when the host has lane-gate rows (`lagrange_loop_lane_gate_rows` not
empty) and the key is not empty; otherwise the task removes a file the role wrote.

A setting made by `systemctl --user set-property` lives in `user.control` and overrides the drop-in with the same
value the role would write, so the stopgap and the role agree.

## Evidence

- On 178 at 2026-11-27 19:00Z: containers in `user.slice` at `CPUWeight=100`, `heavy.slice` 1000, `lagrange.slice`
  100; a train prepush got about 70% of the CPU and its test database about 7%.
- RESHER trains rstrain41 and rstrain42: property tests red on a BEGIN that waited in Postgrex recv until the 180 s
  timeout (Ecto sandbox handle_begin, DBConnection checkout errors); 0 landings from 06:00Z to 19:00Z.
- Role today: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6` (`CPUWeight=1000`),
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/app.slice-10-lagrange.conf.j2:3` (`CPUWeight=100`),
  `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml:25` (the loop that writes them).

## Risks

- A weight above the proof slice's starves the prepush when the containers spin; the databases are idle when no
  test runs, and 2000 is a key, so a host can lower it.
