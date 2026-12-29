## 1. Code

- [x] 1.1 Write `billing/FR-1953/S1` first in `packages/lagrange_billing/test/lagrange/billing/paying_provider_test.exs`, then load the missing attributes in `Lagrange.Resource.Effects.Changes.Record` before the outbox entry. {tokens: 30000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/effects/changes/record.ex -- the load of the record's unloaded attributes before the outbox entry skipped
  Caught-by: packages/lagrange_billing/test/lagrange/billing/paying_provider_test.exs -- "a grant read without its provider, as the admin screen reads it, is refunded there"

## 2. Gates

- [x] 2.1 Run the gates for `lagrange_billing` and `lagrange_resource`. {tokens: 5000} {no-behavior: gate run only}
