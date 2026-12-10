## Reuse record

Use the existing product definition, `Lagrange.Metering.Actions.PeriodTotals`
and the incremental period result that feeds `Lagrange.Billing.PeriodStanding`.
Use the existing conversion rate per plan and keep fractional weighted usage
until the existing credit display or settlement boundary. Isolate the new weight
from stored provider amounts and package defaults.

## Forward review

### Related changes

Axonn's `weight-axonn-cache-hits-at-one-tenth` consumes the policy and agrees with
the shared accounting result in the Studio analytics.

### Options

Two-way door: a product opts into a weight through its existing configuration
surface. A product-only display adjustment would diverge from hard-limit and
overage calculations.

### Load and time budget

Calculate weighted usage during the existing aggregate reads. Preserve their
query count and incremental period cache. Verify a weighted recount agrees with
incremental standing after consumption is recorded.

### Complexity

One additional token category in each affected aggregate. Work remains bounded
by the existing query scope and grouped result size.

### Resource bounds

Use existing windows and tenant/project filters. No new worker, provider call,
ledger backfill, or scan of closed periods is required.

### Recursion and re-entry

The calculation is a read of raw units. Repeated reads with the same policy and
data give the same sum. Existing period cache invalidation handles newly recorded
usage. Deployment or rollback must use a consistent policy for incremental and
full-period totals.

### Failure and degraded mode

Use the existing full-rate default in products without a policy. Validate an
invalid configured weight through the product configuration boundary. An
accounting read failure follows the existing billing read path.

### Security and tenancy

Preserve original tenant and project scoping. Apply the weight to platform-funded
cache-read tokens only. Existing credentials, grants and payment records retain
their accounting semantics.

### Public interface

Extend the existing product configuration and preserve existing callers.
Expose the shared calculation where a product's usage breakdown needs it.

### Observability

Keep raw token counts and provider cost. Compare weighted usage and standing
against raw incident totals in regressions, with a full-rate control.

### Second and third step

The Axonn change pins the reviewed platform revision and enables the rate, then
verifies current-period credits, per-chat display and hard-limit standing on the
same usage data.
