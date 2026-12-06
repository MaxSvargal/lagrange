## Why

The owner, 2026-12-06: "178 is the development server: agents, loops, checks; 130 runs only checks, and only when 178 is overloaded". The loops moved to 178 that day. A fleet row holds one role (`deployment/FR-478`), so the fleet gave 178 the role `:loop` and 130 the role `:check`. `LagrangeHost.Fleet.derive/2` then names only 130 in 178's `check_hosts` (`deployment/FR-1676`), the loop_host role writes `LAGRANGE_MIX_HOST="dev1@130.17.17.61"` into `/etc/lagrange/mix.env`, and every mix of the loops on 178 goes over ssh to 130's seats while 178's own 24 lane-gate seats stay idle (`packages/lagrange_host/lib/lagrange_host/fleet.ex:274` on 476b6907b, and the design's `## Evidence`). Observed 13:40 MSK: four `lagrange-lane-gate` runs from 178 on 130, one a `mix deps.get` hung 27 minutes, which timed out the 178 loop_host converge; at 14:00 both lagrange seats of 130 had been held by one tree since 10:52Z and every run on 178 queued.

## What Changes

- **`deployment/FR-2201`: a fleet row may hold both roles.** `role: [:loop, :check]` (a single atom stays valid). Such a row is a loop host and a check host at once: it routes its heavy runs to its own seats first, then to the other check hosts of its products in row order, so its `check_hosts` and seats file name itself first and the overflow of `coding-loop/FR-1919` reaches 130 only when every seat of 178 is busy. Its derived `authorized` admits its own fleet key, and every host that routes runs to it, with the check host's `restrict` prefix; a host that only forwards a mirror to it keeps the `git-shell` command. `mix host.fleet primary` onto a row that already holds `:loop` keeps every row's role.

The shim reaches the host's own seats over ssh, as it reaches any check host, rather than running `lagrange-lane-gate` itself when the host entry is this host: the seats belong to the row's `ssh` account, so a direct run from a loop account would need that account's rights or sudo, and ssh keeps one path, one account and one key for every seat. The derived peers already give the host its own known-hosts line and fleet-key ssh config.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2201` (added), extending `deployment/FR-478`, `deployment/FR-1676` and `deployment/FR-2042`.

## Non-Goals

- `mix host.fleet add --role` for both roles: the fleet file is edited by hand for the one dual row.
- One key line per purpose for a client that both forwards to and routes to a dual row: sshd uses the first line matching a key, so such a client gets one `restrict` line, which admits both.

## Metric

- Mix runs of 178's loops sent to 130 while a seat of 178 is free: today all of them; after, none.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (`role?/2`, row check, `primary/1`, seats, `check_hosts`, `authorized`, `workstation_seats/1`) and `mix host.fleet primary`.
- Host repositories: after landing, the fleet file (`dev-server-host` `ops/fleet.exs`) gives `check-178` `role: [:loop, :check]` and 178 and 130 converge.
- Granted as hotfix item 20 and implemented in the same lane; this change asks for the requirement's approval.
