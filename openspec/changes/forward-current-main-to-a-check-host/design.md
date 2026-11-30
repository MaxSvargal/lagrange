## Context

A mirror's `post-receive` hook forwards to a list of `[url, key, hold]` built at the top of
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` (lines 8 to 14). The row's own `forward`
had hold 1 and each `lagrange_loop_check_hosts` entry hold 0; `forward URL KEY 1` adds `^refs/heads/main` to the push
when the mirror's `main` and `green` differ (lines 31 to 36 and 43). With a fleet, `LagrangeHost.Fleet.vars/3` fills the
row's `forward` with the next host of the product's chain and refuses `lagrange_loop_check_hosts`
(`deployment/FR-479`), so a check host reached by the fleet came in through the held field.

## Goals / Non-Goals

Goals: a check host reached by the fleet holds the mirror's current `main`; every other forward keeps FR-443.
Non-Goals: see proposal.md.

## Decisions

### D1. The fleet decides the hold, the template reads it

`LagrangeHost.Fleet.derive/2` gives `forward_holds`, per product, `true` unless the next host has role `:check`
(`packages/lagrange_host/lib/lagrange_host/fleet.ex:159`). `LagrangeHost.Fleet.forward_rows/2`
(`packages/lagrange_host/lib/lagrange_host/fleet.ex:58`) puts `forward_hold` into each row it fills. The template writes
`1 if item.forward_hold | default(true) else 0` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:10`).

Rejected: deciding in the template from the URL. The template does not know the fleet's roles, and matching a host
address would treat a hand URL to the same host as a check host.

### D2. A row's own `forward` keeps the hold

A row that sets `forward` is not filled by the fleet and gets no `forward_hold`, so the default `true` keeps FR-443 for
GitHub and every other hand URL. A hand row MAY set `forward_hold: false`; nothing in the fleet writes it there.

### D3. No change to FR-443's text

FR-443 is in `land-green-lanes-in-host-trains` (approved). FR-1529 is a new requirement naming the case FR-443 does not
weigh, a forward whose target is a check host; at archive FR-443's sentence on rows with `forward:` reads with
FR-1529's exception.

## Risks

- A check host now receives an unproven `main`. That is its job (`deployment/FR-455` forwarded it unheld before the
  fleet); a loop host behind it in the chain (`check` forwards to `loop2` in `deployment/FR-478/S1`) still gets the hold
  from 178's own hook, since its next host is `:loop`.

## Evidence

1. Defect read and verified by the orchestrator 2026-11-27 06:05Z (lane brief checkfwd-1127, restated): both 130 hooks
   render `forward gate@178.172.172.255:/srv/git/<repo>.git /etc/lagrange/fleet.key 1` since the 130 converge of
   2026-11-26 16:26Z. 130's green is d0d9980c1 of 2026-11-20; 178's `main` stood at b3e5ad7af (lagrange) and 17c9de53
   (resher), 131 commits behind, until the orchestrator fast-forwarded both by hand.
2. Train77 (trainq log of dev2, 2026-11-27): `05:53:07Z GATING train77-1127`, then
   `05:59:08Z RED train77-1127: heavy run 1795759074077634-e396: exit 1`, then `BISECT train77-1127 lanes=3`. The
   orchestrator's reading: `loop.rehearsal` named 14 changes no lane of the train touched, the diff of a stale base.
3. Code on origin/main 58cbb04e9: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` line
   10 appended the row's forward with a literal `1`, line 13 each check host with `0`;
   `packages/lagrange_host/lib/lagrange_host/fleet.ex` lines 43 to 52 filled `forward` and `forward_key` and nothing else.
4. Search of `openspec/changes` on 58cbb04e9 for `FR-443`, `check host` and `held`: no open change covers a held
   forward to a check host. Nearest: `prove-green-only-on-the-check-host` (approved, unbuilt; green's writer),
   `forward-main-to-the-public-repository-by-fast-forward-only` (approved; the forced push),
   `forward-each-mirror-as-declared` (approved, unbuilt; key path and forward state).
