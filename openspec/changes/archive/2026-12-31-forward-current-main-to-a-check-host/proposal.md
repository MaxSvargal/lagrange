## Why

Since the converge of 130 on 2026-11-26 16:26Z, the mirrors `/srv/git/lagrange.git` and `/srv/git/resher.git` on 130
forward to the check host 178 with `main` held: their `hooks/post-receive` renders
`forward gate@178.172.172.255:/srv/git/<repo>.git /etc/lagrange/fleet.key 1` (verified by the orchestrator 2026-11-27
06:05Z). The fleet (`deployment/FR-478`, `deployment/FR-479`) makes the next host of a product's chain the row's
`forward` (`packages/lagrange_host/lib/lagrange_host/fleet.ex:157`), and the template gives every row `forward` the
hold of `deployment/FR-443` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:10` on the
base, `1` there). Green on 130 is d0d9980c1 of 2026-11-20 and does not move, so `main` on 178 froze at b3e5ad7af
(lagrange) and 17c9de53 (resher). Every 178 heavy run and lane gate then diffed a base 131 commits old: train77 went red
on `loop.rehearsal` for 14 changes no lane touched, and `step:affected` selected far too much (design.md, `## Evidence`).

Before the fleet, a check host came from `lagrange_loop_check_hosts` (`deployment/FR-455`), whose forward has hold 0
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:13`). A check host exists to judge
commits that are not proven yet, so holding `main` from it defeats its purpose. The fleet moved those check hosts into
the row's `forward` and with that into FR-443's hold. The orchestrator fast-forwarded both 178 mains by hand once; this
change makes that unnecessary.

## What Changes

- **`deployment/FR-1529`: a forward to a check host carries `main`.** The fleet's derived forward of a product whose
  next host has role `:check` SHALL forward every head and tag, `main` included, whatever `green` names. A derived
  forward to a `:loop` host, and a row's own `forward` URL, keep FR-443's hold.
- `LagrangeHost.Fleet` gives each derived row `forward_hold` (false for a `:check` target, true otherwise); the
  `post-receive` template reads `item.forward_hold | default(true)` for the hold field.

## Non-Goals

- Moving 130's `green`. Why green stays at d0d9980c1 is a separate fault (`prove-green-only-on-the-check-host`).
- The forced `+refs/heads/*` push of the forward: `deployment/FR-1935` (approved) makes `main` and `green`
  fast-forward only.
- The key path and `forward.state` of `forward-each-mirror-as-declared` (`deployment/FR-468`, approved, not built);
  its template rewrite keeps the hold field this change adds.
- Converging 130. The fix reaches the hooks at the next converge a person runs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1529`, which narrows `deployment/FR-443` for fleet forwards to a check host.

## Metric

- Commits between `main` on 130's mirror and `main` on 178's mirror after a landing: 0 once the forward ends (was 131
  on 2026-11-27 before the hand fast-forward).
- Lanes of a train that `loop.rehearsal` names but the train does not touch: 0 (train77: 14).

## Impact

- `packages/lagrange_host/lib/lagrange_host/fleet.ex`: `forward_holds` in `derive/2` and `forward_rows/2`, used by
  `vars/3`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2`: the hold field of the row's forward.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: the row key's comment.
- `packages/lagrange_host/test/host_fleet_derive_test.exs` and `packages/lagrange_host/test/loop_host_check_hosts_test.exs`
  (`:local_play`).
- Package `lagrange_host`. No app, resource or new module.
