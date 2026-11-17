## Why

Lagrange is to be open-sourced as a product-neutral framework, yet its
`packages/` still say `axonn` on about 1,050 lines in 520 files. Most are
leftovers of the framework's own rename (`platform/FR-080`): test fixtures
that were to get "a neutral name when the file is next touched", internal
keys, wire names a package writes, and a gate rule that knows Axonn's host
accounts (`packages/gatehouse/lib/gatehouse/source_rules/shell.ex:28`). Each row of `ops/baselines/old_names.tsv` excuses its line, so the
gate is green while the packages still name the product. The owner asked to
take the Axonn names out (2026-11-17).

## What Changes

- Every package line that names `axonn` either takes a neutral name or
  stays for a kept reason only: persisted history (migrations and snapshots
  already run, stored values read second), a dated window, the generated-app
  contract that deployed applications read, an upgrader with its notes and
  fixtures, a `not a read:` line, or a copyright line.
- A new `old_names_package_rows` rule fails a row whose glob reaches
  `packages/` with any other reason, so a fixture or internal key cannot be
  allowlisted again.
- Internal names take the platform's name: the changeset context key
  `:axonn_parent`, the transcript ETS table, the step-cost telemetry
  handler, the dev workspace fake's author and directory, the kernel's test
  addresses and the model-access `system` event's `axonn_backend` field.
- Wire names a package writes take the platform's name, and the reader
  accepts both until 2026-12-31: the Oban meta key `axonn_owner`, the drain
  topic `axonn:drain`, the egress proxy's `x-axonn-refused` and the edge's
  `X-Axonn-Upstream-Failed`.
- The canvas fold's attribute names (`data-<prefix>-fold`, `-element`,
  `-theme`) come from the product's configuration, `data-lagrange` when it
  sets none. Axonn sets `data-axonn`, so its stored designs and inspector
  are unchanged.
- The gatehouse rule that refuses a literal host account name reads the
  names from the project's `.gatehouse.exs` (`shell: [account_names: ...]`)
  instead of matching `axonn`.
- About 160 test-fixture rows fall: their tests use neutral names.
- The kit's events, headers and serving path are renamed by the approved
  `drop-the-axonn-defaults-from-the-shell`, whose groups 2 and 3 do not
  depend on its stage 1 and land beside this change. This change does not
  repeat them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `FR-1320` (a package row keeps an old name only for a kept reason).
- `platform`: adds `FR-274` (a wire name a package writes carries the platform's or the product's name).

## Impact

- `ops/lib/gates/source_rules/old_names.ex`, `ops/baselines/old_names.tsv`,
  `ops/test/gates/old_names_test.exs`.
- `gatehouse`: `source_rules/shell.ex`; the root `.gatehouse.exs`.
- `lagrange_canvas`: `fold.ex`, `fold/scanner.ex`.
- `lagrange_kernel`: `tenancy/fair_engine.ex`, `platform_drain.ex`,
  `config/config.exs`.
- `lagrange_test_kit`: `owner.ex`.
- `lagrange_resource`: `changes/read_parent.ex`, `scope/checks.ex`.
- `lagrange_engine`: `roles/model/transcript.ex`, `dev/fakes/engine/workspace/fake.ex`.
- `lagrange_observability`: `step_cost.ex`.
- `lagrange_model_access`: `api.ex`.
- `lagrange_browser`: `egress_proxy.ex`, `priv/template-recorder/*.mjs`.
- `lagrange_hosting`: `routing/caddy_client.ex`.
- Test files across the packages that held a fixture row.
- Axonn: sets the canvas prefix and its host account names; its edge
  fallback test reads the new header. Reelsberry: no edit.

## Consumers

- `apps/axonn/lib/axonn/design/variant/person_edit.ex` and
  `apps/axonn_web/assets/js/inspector/identity.js` read the fold's
  attributes today; Axonn's `config/config.exs` sets the prefix.
- Reelsberry takes the defaults.

Cost: one configuration key in `lagrange_canvas`, one in gatehouse's
`shell` section, one allowlist rule.
Escape hatch: a product that wants other attribute or account names sets
the key; nothing is forked.
