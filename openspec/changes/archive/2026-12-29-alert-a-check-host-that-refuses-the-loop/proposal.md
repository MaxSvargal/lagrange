## Why

The loop host's collector, `lagrange-health-units` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:99`), asks the check host of `LAGRANGE_MIX_HOST` for its load over ssh and, when ssh fails, writes `unread-HOST.txt`. The health pass turns that file into `health:unread:HOST` with the cause "the units of HOST cannot be read" and the act "loginctl enable-linger HOST" (`packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:136`): a check host that refuses the loop's key reads as a user-manager fault of a scope, gets the wrong fix, and is never told to the person. On 217 the check host refused every run for two days and nobody acted (`## Evidence`).

## Evidence

- 2026-12-07..09, loop host 217.194.148.240: `LAGRANGE_MIX_HOST` named `dev1@130.17.17.61`; every ssh from 217 to it ended `Permission denied (publickey)` (exit 255). The collector kept rewriting `unread-dev1@130.17.17.61.txt`; no item reached the orchestrator's inbox as a check host fault and no push went to the person.
- `lagrange-mix` counts ssh's 255 as busy (`coding-loop/FR-1919`), so the loops' runs waited or fell back for the whole time and said only "waits for the first free seat".
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:136` on c0e1f7a194: `unread/1` builds one finding for every `unread-*` file, with the loginctl act.

## What Changes

- **`coding-loop/FR-2169`: a check host that keeps refusing the loop is an alert to the orchestrator and the person.** The collector records each probe of each check host of `LAGRANGE_MIX_HOST` in `checkhost-HOST.txt`: the time, ssh's exit, the class of the failure (`publickey`, `host-key`, `timeout`, `unreachable`, `other`) and the count of consecutive failures. After `lagrange_health_checkhost_refusals` (default 3, about 3 minutes at the collector's cadence) consecutive failures the health pass raises `checkhost:refused:HOST`, naming the class, the first failure's time, the count and the fix for the class; the item goes to the loop inbox for the orchestrator and is marked for the person channel at once, so its push hook sends it. A successful probe resets the count and resolves the item. A check host's failure is no longer reported as `health:unread:HOST`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2169` (added), beside `coding-loop/FR-1616` (the health pass) and `coding-loop/FR-1617` (alert items).

## Non-Goals

- Changing how `lagrange-mix` treats ssh's 255 (`coding-loop/FR-1919`): routing stays as it is; this change makes the fault seen.
- Fixing the fleet route that caused the refusal: `route-every-loop-row-to-the-check-hosts-it-names`.
- Probing hosts other than those of `LAGRANGE_MIX_HOST`.

## Metric

- Hours a check host refused the loop before the person was told: 48 on 2026-12-07..09; target under 0.1 (three collector runs).

## Impact

- `packages/lagrange_host`: `lagrange-health-units` and the role default `lagrange_health_checkhost_refusals`.
- `packages/lagrange_loop`: `Lagrange.Loop.HealthPass.Units` (new `checkhost/2`, `unread/1` skips check host scopes).
