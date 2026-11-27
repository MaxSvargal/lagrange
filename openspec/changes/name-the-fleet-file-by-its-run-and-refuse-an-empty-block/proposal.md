## Why

`mix host.converge` writes the fleet's values for one host to a variables file
and passes it to Ansible with `-e @FILE`. The file is named
`System.tmp_dir!()/lagrange-fleet-#{System.unique_integer([:positive])}.json`
(`packages/lagrange_host/lib/mix/tasks/host.converge.ex`, `fleet_args/3`).
`System.unique_integer/1` is unique only inside one Erlang VM. Two converges
are two VMs, so two of them that start in the same second can draw the same
integer and write one path. The second write replaces the first, and both
plays read the second host's values. The file is also never deleted.

The file name is made at `packages/lagrange_host/lib/mix/tasks/host.converge.ex:286`.

## Evidence

MEASURED 2026-11-22 on one machine: two `mix host.converge` runs started at
10:36:43Z, one for `dev-server` and one for `check-178`, shared one fleet
vars file. `check-178` converged with `dev-server`'s fleet values:
- `blockinfile` with an empty block (`lagrange_fleet.authorized` of a loop
  host at the head of a chain is `[]`) deleted the managed `authorized_keys`
  block of the gate account on `check-178`. Every fleet key was locked out
  for about 2.5 hours.
- the `known_hosts` block named the wrong peer;
- `/etc/lagrange/heavy-seats.exs` was the wrong seats file;
- the `post-receive` hooks got the wrong forwards.

The numbers come from the operator's report of the incident. The two run
logs are not on this host.

## What Changes

- **`deployment/FR-1518`: the fleet vars file is named by its run and removed
  after it.** The name holds the OS process id and at least 16 random
  characters from `:crypto.strong_rand_bytes/1`. The file is created
  exclusively with mode `0600`, so a name that exists fails the converge
  instead of being overwritten. `mix host.converge` deletes it when the play
  ends, whether the play passes, fails or raises.
- **`deployment/FR-1519`: a converge never writes an empty authorized block
  for a host that has clients.** `LagrangeHost.Fleet.vars/3` refuses, naming
  the fleet file, the host and its clients, when the derived `authorized`
  list is empty although the fleet names a host that forwards to this host or
  routes to it as a seat. The refusal says to record the client's key with
  `mix host.fleet add`.

## Non-Goals

- Stamping the vars file with the host name and asserting it in the play. It
  would catch a wrong file by any cause, but the role and the file format
  change for it. Raise it if a third cause appears.
- Locking the converge of one host against a second converge of the same
  host. A second run of one host writes its own values, which are the same.
- Changing which values the fleet derives (`deployment/FR-478`).
- Repairing a host whose block was already deleted: converge it once after
  this lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-1518 and FR-1519 are added.

## Consumers

- `mix host.converge` of the `dev-server` host repository and of the
  `check-178` host repository, the two runs of the incident. Each converge
  gets its own file and a refusal instead of a deleted block.
  Cost: one file create and one delete per converge; a fleet whose client row
  lacks `fleet_key` now stops the converge until `mix host.fleet add` records
  it.
  Escape hatch: none for the file name; a host that has no clients in the
  fleet file is never refused.
- `mix host.converge` of every other host repository that names `fleet:`
  (`deployment/FR-479`) uses the same `fleet_args/3`, so the fix reaches them
  with no call change.

## Impact

- `packages/lagrange_host/lib/mix/tasks/host.converge.ex` (`fleet_args/3` and
  the play call) and `packages/lagrange_host/lib/lagrange_host/fleet.ex`
  (`vars/3`).
- Tests: `packages/lagrange_host/test/host_fleet_vars_file_test.exs`
  (new) and `host_fleet_converge_test.exs` (unchanged, must stay green).
- No role, resource, migration or config change.

## Metric

- Converges that read another run's fleet file: baseline 1 in the 2026-11-22
  incident; target 0, read as no `lagrange-fleet-*.json` left in
  `System.tmp_dir!()` after a converge.
