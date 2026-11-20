## Why

Three host repositories, `dev-server-host` (130.17.17.61), `check-host-178`
(178.172.172.255) and `loop-host-217` (217.194.148.240), were made on
2026-11-19 and 2026-11-20 by copying one and editing it, and every link
between the hosts was written by hand (MEASURED in those repositories'
`ops/ansible/inventory/group_vars/all/loop.yml`):

- The forward chain of each product's mirror: 130 forwards `lagrange`,
  `resher` and `ash_sdui` to 178 (`forward: gate@178.172.172.255:...`,
  `forward_key: /etc/lagrange/check-host.key`), and 178 forwards `lagrange`
  on to 217 (`forward_key: /etc/lagrange/loop-host.key`). Each key was made
  on the source by hand and its public half pasted into the receiver's
  `authorized_keys`, restricted to `git-shell` by hand.
- `known_hosts` of every pushing account, without which the forward's
  `BatchMode=yes` push fails (`roles/loop_host/templates/post-receive.j2:32`).
- The seats a loop host routes heavy runs to.

`run-loop-checks-on-a-check-host` (`deployment/FR-454`, `deployment/FR-455`)
turns two of these into rows, but each row still names the other host, and
the client's public key is still copied into the check host's row by hand.
Adding a fourth host means editing every host it talks to.

## What Changes

- **One fleet file** (`deployment/FR-478`). `ops/fleet.exs` in one host
  repository holds one row per host: `name` (its inventory host name),
  `ssh` (`owner@address`), `role` (`:loop` or `:check`), `products`, `dir`
  (its host repository), and the two public keys the command records,
  `host_key` and `fleet_key`. From the rows alone,
  `LagrangeHost.Fleet.derive/2` gives one host its forwards (each product's
  hosts in row order form a chain; each forwards to the next), the keys it
  authorizes (each predecessor's `fleet_key`, `restrict` on a check host,
  `git-shell` only on a loop host), its peers' host keys, and its seats file
  (every check host holding a product, for a loop host).
- **The converge takes the fleet** (`deployment/FR-479`). A host repository
  whose `ops/host.exs` names `fleet:` gets the derived values as extra
  variables of `mix host.converge`; the derived forward fills a repository
  row that sets none.
- **The role installs the links** (`deployment/FR-480`). `loop_host` keeps
  one key `/etc/lagrange/fleet.key`, one managed block of fleet keys in the
  owner's `authorized_keys`, one of host keys in `/etc/ssh/ssh_known_hosts`,
  an `ssh_config.d` file that uses the fleet key for the peers, and the
  seats file `/etc/lagrange/heavy-seats.exs` that `testing/FR-1437` reads.
- **One command adds a host** (`deployment/FR-481`). `mix host.fleet add
  NAME OWNER@ADDRESS --role loop|check --products a,b --dir PATH` scans the
  host key, writes the row, names the fleet in the new host's
  `ops/host.exs`, converges the new host, records its `fleet_key`, and
  converges every host that shares a product with it.

## Capabilities

### Modified Capabilities

- `deployment`: adds `deployment/FR-478` to `deployment/FR-481`.

## Impact

- `packages/lagrange_host`: new `LagrangeHost.Fleet`, new `mix host.fleet`,
  `mix host.converge` and `LagrangeHost.load/1` (the `fleet` key), new
  `roles/loop_host/tasks/fleet.yml`.
- The host repositories: their hand `forward`/`forward_key` rows and hand
  keys give way to one `ops/fleet.exs`, built by three `mix host.fleet add`
  runs.

## Non-Goals

- Creating a host repository or its first account: `bootstrap-a-fresh-loop-host`
  and `add-a-person-to-the-host`.
- Adding a product to a host that is already in the fleet:
  `add-a-product-to-a-loop-host` (`deployment/FR-450`) edits the host's rows;
  its `products` in the fleet row is edited with it.
- The orchestrator's own list of loop hosts per product
  (`connect-the-orchestrator-to-its-loop-hosts`, `coding-loop/FR-404`).
- Keys of hosts outside the fleet: `lagrange_loop_gate_clients`
  (`deployment/FR-454`) stays for them.

## Overlap

- `deployment/FR-455` (`lagrange_loop_check_hosts`) writes the same seats
  file and forwards to a check host from a hand row. On a host whose
  repository names a fleet, the fleet derives both, so the converge refuses
  `lagrange_loop_check_hosts` beside `fleet:`, naming the fleet.

## Consumers

- The orchestrator adding a check host (`packages/lagrange_host/lib/mix/tasks/host.converge.ex`): one `mix host.fleet add` instead of
  edits in three repositories and two hand key copies.
  Cost: every host sharing a product is converged once more.
  Escape hatch: a row's own `forward` still wins over the derived one.
- The coding loop on each loop host: its mirrors forward and its heavy runs
  find their check hosts from the fleet, with no hand-installed key.
  Cost: a host renamed in its inventory must be renamed in the fleet too.
  Escape hatch: `lagrange_loop_check_hosts` without `fleet:` keeps working.
