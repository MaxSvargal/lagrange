## Context

The model egress of the loop host 178 is one hand-made mihomo unit with
one upstream (see proposal). The role takes it over without the
credentials ever entering the repository or the inventory, adds a second
path through host 130, and makes its failure visible through the loop
host's existing alert path.

## Evidence

- `systemctl cat mihomo-vetin.service` on 178: `ExecStart=/usr/local/bin/mihomo -d /etc/mihomo-vetin -f /etc/mihomo-vetin/config.yaml`,
  `ExecStartPost=/etc/mihomo-vetin/vetin-tun-up.sh`, `Restart=always`, no `User=` (root). The
  config directory is not readable by the lane's account, so no credential was read.
- `/usr/local/bin/mihomo -v`: `Mihomo Meta v1.19.34`.
- `mihomo -t` on a fixture config with a provider file outside `-d`: `path is not subpath of home
  directory or SAFE_PATHS`; with `SAFE_PATHS` set to the provider's directory the check passes. The
  role's rendered config, with two fixture upstreams and the exit, passes `mihomo -t`.
- A fixture mihomo run with `external-controller-unix`: the socket answers `GET /providers/proxies`
  without a secret; the group lists `up-a, up-b, exit-x` in that order for `use: [upstream, exit]`;
  `GET /providers/proxies/exit/exit-x/healthcheck?url=...&expected=...` answers 503
  `An error occurred in the delay test` for a dead member. `mihomo -t` writes nothing into `-d`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:147`: each failed system unit is a
  finding `unit:system:NAME`, with the last line of the file `LAGRANGE_UNIT_LOGS` pairs with it
  (`:154`); a later pass without the failed unit gives no finding.
- `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2`: as root it runs
  `setpriv --reset-env`, through sudo the environment is reset, so a caller's `HTTPS_PROXY` never
  reaches the command.

## Goals / Non-Goals

Goals: the proxy unprivileged and owned by a role; credentials only on the
host; a second path; one probe whose failure is one alert; every launcher
of the agent CLI reaches the proxy. Non-goals: see proposal.

## Decisions

- **D1. Credentials stay on the host.** The upstream entries live in
  `upstream.yaml`, a mihomo `file` provider (0600, the proxy account's).
  The role never templates it. `lagrange-egress-adopt` seeds it once from
  the inventory's `adopt_config`, on the host, prints only `adopted N`,
  and the task is `no_log`. The controller listens on a unix socket in a
  0750 directory of the proxy account instead of a TCP port with a secret,
  so there is no controller secret to keep at all.
- **D2. A new unit beside the hand-made one, not in place of it.** The
  hand-made unit also brings up a TUN for one person's account through its
  `ExecStartPost` scripts, which need root. Replacing it by default would
  cut that person off. The role's proxy listens on the inventory's port;
  `retire_unit` stops and disables the hand-made unit only when the
  inventory names it, and starts it again when the role's proxy then does
  not answer. Recommended inventory for 178: port 7898, no `retire_unit`
  until the TUN has its own home. Options: (a) 7898 beside the hand-made
  unit (recommended: nothing breaks, the loop moves by its env); (b) 7897
  with `retire_unit: mihomo-vetin.service` (one proxy, ends the TUN).
- **D3. Two file providers keep the order.** mihomo puts a group's
  `proxies:` before its `use:` providers; the exit is a second file
  provider (`exit.yaml`, templated, no secret) so `use: [upstream, exit]`
  gives the upstreams first.
- **D4. Alive is any status but 403.** The model API answers 401 or 405
  to an unauthenticated request when reachable and 403 when region
  blocked; `expected-status: 100-402/404-599` in the health checks and the
  probe's `--alive` are the same value.
- **D5. The key is made where it is used.** The tunnel's private key is
  made on 178 and never leaves it; the converge prints its public half for
  130's `lagrange_egress_exit_clients`, the way the check-host key works
  (`deployment/FR-455`). So the converge order is 178, 130, then the
  tunnel connects on its own restart. Each row needs `from`; a key without
  it is refused, since it would open from anywhere.
- **D6. The alert is the failed probe unit.** The loop host's health pass
  already turns a failed system unit into one alert item and resolves it
  when the unit no longer fails, so the probe exits non-zero while any
  path is down and the health service pairs the unit with the status file
  for its last line. No second alert path is added. The loop's egress check
  (`lgegress-1206`) reads the last line of `/run/lagrange-egress-probe/status`.
- **D7. One env file for every launcher.** `/etc/lagrange/egress.env`
  holds the address. The steward reads it through a drop-in;
  `lagrange-as` passes its three proxy variables and nothing else; the
  loop group's login shells (lanes and orchestrator sessions) source it.
  The loop turns are `lgegress-1206`'s; its inventory variable should take
  the value of `lagrange_egress_url`.
- **D8. Fail closed.** A config the proxy's check refuses is not written;
  a missing binary, port, provider file or exit field fails the converge
  naming it.

## Risks / Trade-offs

- [The loop group's login shells send all HTTPS through the proxy] ->
  hex and git over HTTPS follow the proxy's health; the probe makes that
  visible, and `NO_PROXY` keeps loopback direct.
- [`StrictHostKeyChecking=accept-new` trusts 130's key on first use] ->
  the same rule as the check-host key; pinning it is a later inventory
  field.
- [`:local_play` role tests cannot run on a converged host] -> the
  scripts have plain tests; the role tests run where `mix test.tiers`
  runs them (a container or an unconverged machine).

## Forward review

### Related changes

- `lgegress-1206` (sibling lane, no change on `origin/main` yet): puts `HTTPS_PROXY` into the loop turns and classes a
  403 as a machine failure; it should take `lagrange_egress_url` as its value and read the probe's status file.

### Options

Two-way door: a new unit beside the hand-made one, or in its place by `retire_unit` (design D2).

### Load and time budget

One probe a minute: one request through the port and one health check per member, each bounded by 15 s; the proxy's
own health checks every 60 s.

### Complexity

O(members) per probe.

### Resource bounds

The proxy unit holds `MemoryMax=512M`; the status file is a few lines, replaced whole.

### Recursion and re-entry

n/a: a oneshot probe from a timer; systemd never starts a second run while one runs.

### Failure and degraded mode

Proxy down: the probe fails, `egress down`, one alert. A member down: the fallback moves on within one check
interval, `egress degraded`, one alert. Controller unreachable: degraded. The probe itself missing a run: the health
pass's missed-timer finding.

### Security and tenancy

Credentials stay in a 0600 file on the host; no root, no capability, loopback only; the controller has no TCP port;
the exit key is restricted to port forwarding from one address.

### Public interface

Inventory keys `lagrange_egress_proxy` (`port`, `adopt_config`, `retire_unit`, `exit`) and
`lagrange_egress_exit_clients`; the file `/run/lagrange-egress-probe/status`; `/etc/lagrange/egress.env`.

### Observability

The status file and the health pass's `unit:system:lagrange-egress-probe.service` item with the verdict line.

### Second and third step

A third member (another exit host) is one more inventory exit; pinning the exit's host key in the inventory.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:147`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`,
`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2`.
