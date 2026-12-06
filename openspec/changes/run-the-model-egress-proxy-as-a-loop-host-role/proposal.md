## Why

The owner, 2026-12-06 (translated): "The proxy must work."

The dev server loop host (178) cannot reach the model API directly: a
request to `api.anthropic.com` answers HTTP 403, a region block. Every
agent turn, lane, steward pass and orchestrator session on it goes through
one local mihomo proxy that a person installed by hand:
`/etc/systemd/system/mihomo-vetin.service` (read with `systemctl cat`),
running as root, its config `/etc/mihomo-vetin/config.yaml` holding one
upstream in one `select` group. Nothing probes it and nothing alerts when
it fails, so one upstream outage stops all agent work silently. Host 130
has open direct egress (a `POST /v1/messages` answers 401 in 0.19 s,
measured 2026-12-06 15:35Z), so it can carry a second path.

No living requirement covers this: `model-access/FR-030` confines a
`WebFetch` launch to the platform's fetch-policy proxy, which is a
different proxy with a different job; the loop host's health pass
(`deployment/FR-1616`) alerts on failed units
(`packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:147`), but
no unit watches the model egress. See design.md, Evidence. The sibling lane `lgegress-1206` puts `HTTPS_PROXY` into the
loop turns' environment and classes a 403 as a machine failure; this change
owns the proxy itself, its second path, its probe, and the other
launchers.

## What Changes

- **`deployment/FR-2208`**: a new `egress_proxy` role runs the proxy as
  `lagrange-egress-proxy.service` under an unprivileged account, bound to
  `127.0.0.1`, its controller on a unix socket; it templates a
  credential-free config and keeps the upstream credentials in a host-local
  0600 provider file that it seeds once, on the host, from the hand-made
  config, printing nothing. A config the proxy's own check refuses is never
  written; a hand-made unit named for retirement runs again when the role's
  proxy does not answer.
- **`deployment/FR-2209`**: the group becomes `fallback` with a health check
  against the model API (any status but 403 is alive), the upstreams first,
  then an ssh SOCKS tunnel through the exit host; the exit host installs the
  tunnel key restricted to port forwarding from one address.
- **`deployment/FR-2210`**: a probe every minute through the port and each
  member, writing `/run/lagrange-egress-probe/status`; its failed unit is
  the alert the health pass raises and clears.
- **`deployment/FR-2211`**: one env file with the proxy's address, read by
  the steward's unit, `lagrange-as` and the loop group's login shells.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: `deployment/FR-2208` to `deployment/FR-2211` (added).

## Non-Goals

- Installing or pinning the mihomo binary: the role requires it at
  `lagrange_egress_binary` and fails naming the path when it is missing.
- The loop turns' environment and the 403 classification (`lgegress-1206`).
- Retiring the hand-made unit by default: it also runs a TUN for one person
  (design D2).

## Metric

- Now: one upstream, no probe, no alert; an upstream outage stops every
  agent with nothing raised.
- Target, a week after the converge (`MEASURED <date>`): every minute holds
  a status line; an upstream outage moves traffic to the exit within one
  health-check interval (60 s) with `egress degraded` raised, and no agent
  turn fails on a 403 while either path is alive.

## Impact

- lagrange_host: the new role `priv/ansible/roles/egress_proxy`, its entry
  in `priv/ansible/roles/roles.exs` (loop play, `loop_host` tags, and
  `python3-yaml` in the loop packages), `roles/access/defaults/main.yml`
  (the exit account in `AllowUsers`), `roles/toolchain/templates/lagrange-as.j2`
  and `roles/loop_host/templates/lagrange-health.service.j2`.
- Tests: `packages/lagrange_host/test/egress_proxy_role_test.exs`,
  `egress_proxy_probe_test.exs`, `egress_proxy_adopt_test.exs`, and
  `lagrange_as_test.exs`, `host_plays_test.exs`, `base_packages_test.exs`.
- Deploy: converge 178 (prints the tunnel key), add the key to 130's
  inventory, converge 130, then converge 178 again or let the tunnel's
  restart reach 130.
