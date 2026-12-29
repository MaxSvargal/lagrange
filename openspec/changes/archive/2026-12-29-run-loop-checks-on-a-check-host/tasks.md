## 1. Gatehouse

- [x] 1.1 Write `testing/FR-1438/S1` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`; it is red on the base, where the remote seat is passed over. Then take the local duration in `Route.decide/4` for a remote seat with none. Oracle: estimating also when the local seat has none sends a run with no duration anywhere away. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/route.ex -- `decide/4` borrows no local duration for a remote seat with none
  Caught-by: packages/gatehouse/test/gatehouse/heavy_route_test.exs -- "a busy local seat sends the run to a seat with no durations"
- [x] 1.2 Write `testing/FR-1437/S1` first in `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs`; it is red on the base. Then read the seats file in `Remote.seats/1`. Oracle: keying by the checkout's path instead of its basename adds no seat. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_host_seats_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- the host seats file keyed by the checkout's path instead of its basename
  Caught-by: packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs -- "a host file adds a check host"

## 2. Hosts

- [x] 2.1 Write `deployment/FR-472/S1` and `S2` first in `packages/lagrange_host/test/host_converge_admin_verified_test.exs`; both are red on the base. Then pass the flag in `mix host.converge` for a loop host. Oracle: passing it for `root` fails S2. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/host_converge_admin_verified_test.exs` green.
  As built: S1 was red on the base, S2 passes there too (the base passes no flag); the user is the host's `ansible_user`, else the inventory's loop vars.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.converge.ex -- `admin_verified/3` without the `"root"` exclusion
  Caught-by: packages/lagrange_host/test/host_converge_admin_verified_test.exs -- deployment/FR-472/S2
- [x] 2.2 Write `deployment/FR-454/S1` first in `packages/lagrange_host/test/loop_host_gate_clients_test.exs`; it is red on the base. Then add `lagrange_loop_gate_clients` to the `loop_host` role. Oracle: replacing the whole file loses the person's key. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_gate_clients_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/gate_clients.yml -- the keys written with `copy` over the whole file instead of `blockinfile`.
  Caught-by: packages/lagrange_host/test/loop_host_gate_clients_test.exs -- the person's key is gone.
- [x] 2.3 After 2.2, write `deployment/FR-455/S1` first in `packages/lagrange_host/test/loop_host_check_hosts_test.exs`; it is red on the base. Then add `lagrange_loop_check_hosts` to the `loop_host` role: the key, the forwards beside a row's own and the seats file. Oracle: regenerating the key each converge fails the second converge's no-change. {tokens: 60000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_check_hosts_test.exs test/loop_host_mirrors_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/check_hosts.yml -- the key task removes the key and runs `ssh-keygen` on every converge.
  Caught-by: packages/lagrange_host/test/loop_host_check_hosts_test.exs -- the second converge reports a change.

- [x] 2.4 Write `deployment/FR-456/S1` first in `packages/lagrange_host/test/toolchain_probe_cwd_test.exs`; it is red on the base, where the probe inherits the ansible user's home and the BEAM of `gate` dies reading it. Then run the probe with `chdir: /`. Oracle: `chdir` on the hand-install assert instead of the probe fails S1. {tokens: 10000}
  Verify: `cd packages/lagrange_host && mix test test/toolchain_probe_cwd_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/tasks/links.yml -- the probe's `chdir: /` removed
  Caught-by: packages/lagrange_host/test/toolchain_probe_cwd_test.exs -- "the probe runs from the root directory"
- [x] 2.5 Write `deployment/FR-455/S2` first in `packages/lagrange_host/test/loop_forward_key_row_test.exs`; it is red on the base, where `forward_key` reads as a credential. Then let `LoopRows` pass it. Oracle: passing every key ending `_key` lets `api_key` through. {tokens: 10000}
  Verify: `cd packages/lagrange_host && mix test test/loop_forward_key_row_test.exs test/loop_repo_env_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_rows.ex -- `forward_key` left out of the allowed row keys
  Caught-by: packages/lagrange_host/test/loop_forward_key_row_test.exs -- "a row's forward_key passes the credential refusal"
- [x] 2.6 Write `deployment/FR-457/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs`; it is red on the base, where the clones are made with `--no-checkout` and `mix gatehouse.heavy` finds no `mix.exs`. Then check the first clone out and run its setup as the loop checkouts' setup runs, keyed by the lock file. Oracle: checking out every seat's clone costs a full tree per seat and fails the disk assertion. {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_warm_test.exs test/loop_host_lane_gate_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/lane_gate.yml -- every seat's clone made without `--no-checkout`.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs -- the second seat holds a work tree.
- [x] 2.7 Write `deployment/FR-458/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_env_test.exs`; it is red on the base, where `lane-gate.env.j2` carries no row env and `systemd-run` sets only `GATEHOUSE_LOCAL_ONLY`. Then write the row's `env` into the lane-gate settings and pass each to the unit with `--setenv`. Oracle: writing the env only into the settings file leaves the unit without it. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_env_test.exs test/loop_host_lane_gate_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the row env written to the settings only, with no `--setenv` for it on `systemd-run`.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_env_test.exs -- the gate sees `RESHER_TEST_PG` unset.
- [x] 2.8 Write `deployment/FR-470/S1` first in `packages/lagrange_host/test/toolchain_phx_new_home_test.exs` with a `mix` stub that writes under `MIX_HOME`; it is red on a base without the task. Then keep the `phx_new` task in `roles/toolchain/tasks/main.yml` that installs into the pinned `MIX_HOME` once. Oracle: installing per account under `~/.mix` leaves `MIX_HOME/archives` without it. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/toolchain_phx_new_home_test.exs test/loop_host_tools_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/tasks/main.yml -- the task's `creates` points outside `MIX_HOME/archives`, so the second converge installs again.
  Caught-by: packages/lagrange_host/test/toolchain_phx_new_home_test.exs -- `changed=0` on the second converge.
- [x] 2.9 Write `deployment/FR-471/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_base_test.exs` with a mirror whose `main` moves after the seat clone is made; it is red on a base where the run fetches only `refs/remotes/origin/*`. Then fetch the mirror's heads into the clone's own branches before the checkout. Oracle: updating only `origin/main` leaves the clone's `main` at A. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_base_test.exs test/loop_host_lane_gate_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-seat-fetch -- the seat fetch writes only `refs/remotes/origin/*`.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_base_test.exs -- the gate sees `develop` at A.
- [x] 2.10 Write `deployment/FR-473/S1` first in `packages/lagrange_host/test/toolchain_git_default_branch_test.exs`, a local play of the task against a scratch `/etc/gitconfig` path; it is red on a base without the task. Then keep the task in `roles/toolchain/tasks/main.yml`. Oracle: setting it in one account's `~/.gitconfig` leaves another account's `git init` on master. {tokens: 20000}
  Verify: `cd packages/lagrange_host && mix test test/toolchain_git_default_branch_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/tasks/main.yml -- the task sets `init.defaultBranch` to master.
  Caught-by: packages/lagrange_host/test/toolchain_git_default_branch_test.exs -- HEAD is `refs/heads/master`.

## 3. Gates

- [x] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-loop-checks-on-a-check-host --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
