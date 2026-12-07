## Why

The owner, 2026-12-06: the check host 178.172.172.255 becomes the development server (agents as pool users dev1bel and dev2bel, the coding loops, the checks); the old primary 130.17.17.61 runs only checks, and only when 178 is overloaded.

Today 130 is the git primary: its `/srv/git/*.git` take every push and its post-receive force-pushes every head other than main and green to the next host of the chain (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:52`, `'+refs/heads/*:refs/heads/*'`). The fleet derives that chain from row order alone (`packages/lagrange_host/lib/lagrange_host/fleet.ex`, `next/3` before this change), so no row says which host is the primary, and nothing on 178 stops a loop there from pushing to its own mirror, whose branches the next forward from 130 then overwrites. Two hosts can take client pushes at once.

## What Changes

- **`deployment/FR-2042`: the fleet names its git primary** (`primary:`, a loop row; else the first loop row), and each product's chain starts there. The derived values say whether a host is the primary and, per product it does not head, the primary's url and the hosts that forward to it.
- **`deployment/FR-2043`: a forward target refuses every push but its forwarders'.** Its mirror holds `lagrange-forward-target`; the pre-receive hook admits a push only with the push option `lagrange-forward=NAME` of a listed host and otherwise names the primary. Fleet forwards send the option.
- **`deployment/FR-2044`: `mix host.fleet primary NAME` switches the primary.** The old primary pushes every head and tag to NAME with no forced refspec (a non-fast-forward stops it, the fleet unchanged), then the fleet flips and the old primary converges first, NAME next, then the hosts sharing their products.
- **`deployment/FR-2047`: a target never refuses its forwarder because of converge order.** On 2026-12-06 06:06Z the check host 178 converged with the guard while the primary 130 still ran a forward that sends no option: 32 forwards refused in 10 minutes in 130's `/srv/git/resher.git/forward.log`, and no lane branch reached 178. A target now arms its guard when a listed forwarder first sends the option, admitting a push without it until then with a warning; a forward to a mirror without push options is sent again without one. Hosts converge in any order.
- **`deployment/FR-2045`: the fleet alone decides where clients push.** A row's own `forward:` into a fleet host is refused; the train runs only on the primary and its units are removed elsewhere. Clients push to their host's mirror, so a switch edits no client.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2042` to `deployment/FR-2045` and `deployment/FR-2047` (added).

## Non-Goals

- Moving the train's queue state between hosts: the runbook drains the train first.
- Pushing from a target host's accounts to the primary (a `pushInsteadOf` and a key on the primary): a target runs checks only, so its clients get a refusal naming the primary instead of a new credential.
- Hand `lagrange_loop_check_hosts` rows outside a fleet: they get no guard; a fleet already refuses them.

## Metric

- Hosts of a fleet whose mirrors take a client's push: today every host (3 in the 130/178/217 fleet); after, 1.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (`primary/1`, `url/2`, `derive/2`'s `name`, `primary`, `targets`, the refused hand forward), `mix host.fleet primary`, the loop_host role's `mirrors.yml`, `post-receive.j2`, `lagrange-msgcheck-pre-receive`, `trainq_off.yml`, `main.yml` and `defaults/main.yml`, `usage-rules/hosts.md` (the runbook).
- Host repositories `dev-server-host` and `check-host-178`: converge both, in either order, on this Lagrange, then run the switch.
