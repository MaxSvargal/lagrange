## Why

The package surface baselines list 1,035 `unused` rows. A classification of
every row (by qualified name and in-file local calls; heuristic, re-checked
per row in the tasks) gives:

| class | rows | what it means |
|---|---|---|
| internal | 809 | called only inside its own package |
| product-called | 114 | called by axonn or Reelsberry |
| stale: another Lagrange package calls it | 27 | the row is wrong |
| test-only | 27 | called only from tests |
| no caller | 47 | about 41 dead, 6 false or stale |
| stale: module gone | 8 | five `Axonn.*` workers, `Billing.UsageReporter.run/0`, `Billing.Workers.ProcessEvent.enqueue/1`, `Run.Request.Refused.message/1` |
| `@impl` callbacks | 3 | called by their behaviour |

Of the 47 with no caller, `Lagrange.Secrets.secret_for/4` is an
`AshAuthentication.Secret` callback and stays; `Billing.account_for/1`,
`provider/0`, `store_event/2`, `webhook_secret/0` and
`ModelAccess.Images.Gemini.generate/1` have no definition any more. The
rest are dead: mostly zero-arity accessors of module attributes
(`max_faces/0`, `thresholds/0`, `statuses/0`, `default_expiry/0`) and
`Billing.request_cancel/3`, `request_credit/4`, `request_plan_change/4`.

How it happened:

- accessors added to expose an attribute to a test or spec that later
  changed; they were already unused when the baseline was first written on
  2026-10-17 (axonn `08e7cc1a75`), so the ratchet froze them;
- callers moved in refactors: `Pipelines.*_values` to the product registry
  (axonn `b0177c58c1`, `93c5df7325`, 2026-10-15/16); `Billing.request_*`
  superseded by `request_subscription_*` in the 2026-10-12 bug-fix wave
  (`e75dad735a`); `Invitation.default_expiry/0` after
  `own-subscriptions-through-payments` (2026-10-23);
- the root cause: `Gatehouse.PackageSurface` never fails on a stale row, a
  row whose function is gone or now has a caller, so baselines rot.

Every unused public function is API a product may start to depend on and a
pin bump must keep.

Depends on: `check-the-products-at-lagrange-head`, `split-the-platform-package`,
`fix-framework-name-leaks` (it drops the 8 `Axonn.` rows and reports rows
whose module is gone), `fail-the-gate-on-stale-rows` (the root-cause gate).

## What Changes

- **Dead code is deleted, not hidden for a pin.** Each of the ~41 dead
  functions is deleted after the canary and `mix xref callers` confirm no
  caller in Lagrange, axonn or Reelsberry at Lagrange HEAD. The
  classification is a starting list; xref decides.
- **Stale rows drop:** the 27 called by another Lagrange package, the 5
  with no definition and the 3 module-gone rows not covered by
  `fix-framework-name-leaks`.
- **Test-only accessors:** case by case, the test asserts the behaviour the
  attribute drives, and the accessor is deleted.
- **Internal-only rows (809):** `@doc false` or `@moduledoc tier:
  :internal`, never deletion; the function keeps its callers.
- **Product-called rows (114):** documented public API, listed in the
  package's usage rules.
- **Root-cause fix** lives in `fail-the-gate-on-stale-rows`
  (`testing/FR-303`, every bookkeeping kind); this change runs after it, so
  the pass ends with a baseline the gate holds.

## Non-Goals

- Renaming kept functions.
- Hiding dead functions behind `@doc false` for one pin.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None; the gate is `fail-the-gate-on-stale-rows`.

## Impact

`packages/*/lib`, `packages/*/surface.baseline`,
`gatehouse/package_surface.ex`, the tests of the test-only accessors.
Metric: `unused` rows, 1,035 today, to the internal and product-called rows
that remain undocumented (target 0 after the pass); ratchet: the existing
"only shrink" baseline, now also failing on stale rows.

## Consumers

- axonn and Reelsberry: no change for the 114 rows they call; the canary
  proves both still compile and pass at Lagrange HEAD.

Cost: one pass per package. Escape hatch: restore a
function from git when a product needs it, with a caller.

## Open questions

- Resolved: delete dead code, do not hide it for one pin (user, 2026-10-29).
