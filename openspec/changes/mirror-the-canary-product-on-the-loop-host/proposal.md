## Why

The loop host cannot run the canary tier, because it holds no checkout of the
Axonn product. `Canary.products/2` fetches a product the host mirrors from
`<LAGRANGE_CANARY_MIRRORS>/<product>.git` and otherwise falls back to the
declared address, for which the host holds no credentials (`ops/lib/canary.ex:38-54`,
`testing/FR-923`). `ops/canary.exs` declares Axonn at
`git@github.com:GravitinoUp/axonn.io-elixir.git`, ref `main`.

The host role makes a bare mirror for each `lagrange_loop_repos` row but
never fills it: refs are "read and never written", and an empty mirror only
draws a warning telling a person to push by hand (`roles/loop_host/tasks/mirrors.yml:2`,
`:65-82`). The `forward:` hook pushes out of a mirror, not into it. So the
canary product is mirrored only if a person pushed it, and nothing keeps it
at a pinned revision.

## What Changes

- **A row can name a source** (`deployment/FR-347`). A `lagrange_loop_repos`
  row, or a new `lagrange_canary_products` row, with `source` and `ref`
  makes converge fetch the source into the bare mirror and move the mirror's
  ref to the pinned `ref` revision. The credential stays a person's step, as
  for `forward_key`.
- **Converge is idempotent and says what it did** (`deployment/FR-348`). A
  converge that finds the mirror already at the revision changes nothing and
  reports `ok`; a moved pin reports `changed` with old and new revision; a
  fetch that fails reports the failure and leaves the mirror as it was.

## Non-Goals

- Choosing the pin: `ops/canary.exs` and `pin-products-to-a-stable-release-tag`
  decide the ref.
- Storing the credential on the host.

## Capabilities

### Modified Capabilities

- `deployment`: adds `deployment/FR-347` and `deployment/FR-348`.

## Impact

- `packages/lagrange_host`: `roles/loop_host/tasks/mirrors.yml`,
  `defaults/main.yml` (`lagrange_loop_repos`), `LoopRows` validation
  (`loop_rows.ex:30-60`), Molecule test beside `loop_host_prepush_test.exs:240`.
- Ids `deployment/FR-347` and `deployment/FR-348` were reserved with
  `mix gatehouse.openspec.id_next`.

## Consumers

- RESHER: through `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml`, the canary tier runs on the host's prepush.
  Cost: one fetch per converge. Escape hatch: a row without `source` behaves
  as today.
- Axonn, Reelsberry: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12: the loop host had no checkout of the Axonn canary product, so
  the canary tier could not run on the server.
