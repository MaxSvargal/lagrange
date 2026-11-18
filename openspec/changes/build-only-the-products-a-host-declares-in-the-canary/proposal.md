## Why

MEASURED 2026-11-16: on the loop host dev1 every Lagrange prepush prints `canary: skipped axonn fetch` and `Host key verification failed`. `ops/canary.exs:4` declares Axonn at `git@github.com:GravitinoUp/axonn.io-elixir.git`, and dev1 has no GitHub host key and no read key. Owner decision 2026-11-16: Axonn is not held on dev1 beside RESHER, they live on different servers, so dev1 gets no Axonn mirror, source or secret.

The canary today cannot tell "this host does not build this product" from "this host failed to fetch it". It tries every product in `ops/canary.exs` on every host (`Ops.Canary.products/2` at `ops/lib/canary.ex:42`, `run/3`, `removed/2`, `stamp/1`), and a fetch that fails is a yellow `skipped ... fetch` line carrying git's error. A person reading dev1's prepush sees a red-looking error for a product that was never meant to be there, and cannot tell that from a real fetch fault on a product that is.

What the code does today for Axonn against a new Lagrange (the read for this change):

- The `canary` step of `.gatehouse.exs` (`mix lagrange.canary`) runs inside `mix prepush` on the machine that runs it, for every product of `ops/canary.exs`, so on the operator's Mac, which holds a GitHub key, Axonn is cloned and built at the Lagrange commit being pushed (`testing/FR-295`). That is the check this change leaves in place.
- Axonn's own pin bump, `mix lagrange.upgrade`, runs the product's `mix precommit` at the new ref before it writes the commit message (`platform/FR-075`). That is the second check, run where Axonn lives.
- dev1 never built Axonn: the fetch always failed, so no verdict has been lost by this change.

## What Changes

- **A host declares the products it builds** (`deployment/FR-413`). A host variable `lagrange_loop_canary_products` reaches the prepush run as `LAGRANGE_CANARY_PRODUCTS`. Unset, nothing changes, so a developer machine builds every product.
- **A product the host does not declare is a named, expected skip** (`testing/FR-1300`). The canary prints `canary: axonn: not on this host; checked by <where>`, makes no git call for it, and the step stays green. `<where>` is an `elsewhere:` text on the product in `ops/canary.exs`. In-repo products always build; a blocking product the host leaves out fails, as an unreachable verdict does (`testing/FR-924`).
- **A declared product that cannot be fetched warns** (`testing/FR-1301`), naming the product, its source and git's output, instead of the quiet `skipped`. A declared name that `ops/canary.exs` lacks warns too.
- **A person task** (task 3.1): declare the list for dev1 in the host's `loop.yml`, converge, and read one prepush's canary lines.

## Non-Goals

- Any Axonn mirror, source, key or row on dev1, and any change to Axonn's landing steps.
- Putting RESHER into the canary. RESHER is not a product of `ops/canary.exs`; its GitHub address is not in this repository. See the open question in the hand-back.
- Changing how a product is fetched, the existing `LAGRANGE_CANARY_MIRRORS` mirror lookup (`testing/FR-923`), or a blocking product's rules.
- The approved `mirror-the-canary-product-on-the-loop-host` (`deployment/FR-347`, `FR-348`), which has the host fetch a source into a mirror. It conflicts with the owner's decision for Axonn; whether it is withdrawn or kept for another product is a person's call.

## Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1300` and `testing/FR-1301`.
- `deployment`: adds `deployment/FR-413`.

## Impact

- `lagrange_ops`: `Ops.Canary` (`products/3`, `run/3`, `removed/2`, `stamp/1`, `outcome/3`, `line/1`), `ops/canary.exs` (`elsewhere:` on `axonn`), `ops/test/canary_test.exs`.
- `lagrange_host`: `roles/loop_host/templates/prepush.env.j2`, `files/lagrange-prepush`, `defaults/main.yml`, `LoopRows`, `test/loop_host_prepush_test.exs`, CHANGELOG.
- The ids `testing/FR-1300`, `testing/FR-1301` and `deployment/FR-413` were reserved with `mix gatehouse.openspec.id_next`.

## Consumers

- RESHER (dev1): through `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`, the canary names what it skips and stops printing a fetch error.
  Cost: one host variable in `dev-server-host`.
  Escape hatch: leave the variable unset and every product is tried as today.
- Axonn, Reelsberry: no change in their trees. Axonn is checked on the operator's machine and by its pin bump.

## Evidence

- 2026-11-16: dev1 prepush canary line `skipped axonn fetch`, `Host key verification failed` (MEASURED, reported by the owner).
