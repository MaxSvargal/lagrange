## Context

See proposal.md, Why. Measured on `main` at 28acc7746 with
`git grep -n -i axonn -- packages ':!*/CHANGELOG.md'`: 1,046 lines in 520
files. By the reason of the `ops/baselines/old_names.tsv` row that covers
them:

| Kind | Lines (about) | Outcome |
|---|---|---|
| Resource snapshots and migrations already run | 300 | kept: `persisted:` |
| Test fixtures, "a neutral name when next touched" (160 rows) | 330 | renamed |
| Upgraders, `UPGRADING.md`, their fixtures | 150 | kept: `upgrade:` |
| Window reads owned by `port-the-products-to-the-standard-connection` (2026-12-31) | 60 | kept: `window:` |
| Kit events, headers, serving path | 40 | renamed by `drop-the-axonn-defaults-from-the-shell` groups 2-3 |
| Generated-app variables written beside the new names | 40 | kept: `generated-app contract:` |
| Stored values read second (refs, files, DNS labels, Stripe metadata, narration tool, HMAC label, extension name) | 40 | kept: `persisted:` |
| Internal keys, wire names, canvas attributes, gate account names, test config | 60 | renamed or configured |
| Copyright | 27 | kept: `copyright` |

## Goals / Non-Goals

**Goals:**
- A package says `axonn` only for a kept reason, and the gate holds that
  (`testing/FR-1320`).
- No deployed application, queued job, stored design or running Caddy
  breaks across the bump (`platform/FR-274`).

**Non-Goals:**
- Ending the reads `port-the-products-to-the-standard-connection` owns
  until 2026-12-31. Its task 4.6 retires them; a second owner would split
  the rows.
- Dropping the generated-app variables (`AXONN_DB_*`, `AXONN_AI_*`,
  `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`). An
  application generated before the rename reads them from its own
  `runtime.exs`, and the platform cannot rewrite a deployed application's
  source. They go when no stored application reads them, which needs a
  production read.
- Rewriting migrations and resource snapshots already run, the HMAC label
  that derives every sandbox's `secret_key_base` (changing it signs out
  every visitor of every generated application) and the extension name
  `axonn_extensions` that generated applications' snapshots record.
- The copyright holder in `LICENSE`. It names the legal owner, which only
  the owner changes.
- `ops/`, `docs/` and `openspec/`, which are outside `packages/`.

## Decisions

1. **Kept kinds are reason prefixes.** A package row's reason starts with
   `persisted:`, `window:`, `generated-app contract:`, `upgrade:`,
   `not a read:` or `copyright`. The new rule reads only the prefix, so the
   existing `window` and `not a read:` checks keep working unchanged.
   - Alternative: a separate allowlist for packages. Rejected: two files
     for one rule, and `old_names_rows` already reports a dead row.

2. **A written wire name gets the new name and its reader takes both
   until 2026-12-31.** `lagrange_owner` is written and `axonn_owner` read
   second, so jobs queued before the deploy keep their owner. The drain
   subscribes to and broadcasts on both topics, so an old
   node mid-rolling-restart is still heard. The edge's failure header is
   written as `X-Lagrange-Upstream-Failed`; a route a running Caddy holds is
   rewritten at its next route update. The window rows carry this change
   as owner and the same date as the other window, so one sweep retires
   them all.
   - Alternative: rename with no read of the old name. Rejected for the
     job meta and the drain topic, which old nodes and queued jobs still
     carry during the deploy.

3. **Canvas attribute names are the product's.** `config :lagrange_canvas,
   attribute_prefix: "data-axonn"` in Axonn; the default is
   `data-lagrange`. A stored design keeps its marks, and Axonn's inspector
   and tests are unchanged.
   - Alternative: rename to `data-lagrange-*` and rewrite stored designs.
     Rejected: a data migration over every stored design for no behaviour
     change, and Axonn's inspector JavaScript ships inside generated
     applications already deployed.

4. **Gatehouse takes account names from configuration.** `shell:
   [account_names: [...]]`; unset matches nothing. Lagrange's own
   `.gatehouse.exs` lists the names its host scripts must not restate.

5. **The kit's names stay with their approved change.**
   `drop-the-axonn-defaults-from-the-shell` groups 2 and 3 (events,
   headers, edge health path, upgrader) need nothing from stage 1, so they
   land now in that change, with its tasks checked there. Its group 1 and
   task 2.4 still wait for stage 1.

**Enforcement mechanism.** `old_names_package_rows` in `source_rules`
(`mix precommit`) fails a package row of another kind, naming its line in
the allowlist; `old_names` and `old_names_rows` already fail an uncovered
line and a dead row. `FR-274`'s scenarios are tests in contract.yaml.

**Reuse record.**
- `Ops.Gates.SourceRules.OldNames` and its allowlist. Adopted, one rule added.
- `Application.get_env/3`. Adopted for the canvas prefix: `lagrange_canvas`
  does not depend on `lagrange_kernel`, so `Lagrange.Config` is out of reach.
- `Gatehouse.Config.section/2`. Adopted for the account names.
- `Lagrange.Config.product_slug/0`. Not adopted for the canvas prefix:
  Axonn's stored marks are `data-axonn-*` while its slug could change, and
  a prefix is a wire name, not a display name.
- `Lagrange.Product.Upgrade.run/4`. Not adopted: nothing in a product's
  source names the renamed internal keys.

## Risks / Trade-offs

- [A fixture rename changes what a test proves] → A test that asserts an
  old name is read stays under `upgrade:` or `window:`; only rows whose
  reason was "a neutral name when next touched" are renamed, and each
  package's suite runs after its files change.
- [A product's own code reads `:axonn_parent` or `axonn_owner`] → Neither
  product does (`git grep` in Axonn and Reelsberry at the time of writing).

## Migration Plan

1. Land this change and the kit groups of
   `drop-the-axonn-defaults-from-the-shell` in Lagrange.
2. Axonn bumps its pin with `mix lagrange.upgrade`, sets the canvas prefix
   and its account names, and runs its precommit.
3. On 2026-12-31 the window rows fall with the others.

Rollback: revert the commit range; the readers of both names make a
rollback after a deploy safe.
