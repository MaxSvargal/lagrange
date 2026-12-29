## 1. The stamp is judged by its roles (`coding-loop/FR-12415`)

- [x] 1.1 Compare the roles of the stamp's commit and of the pin before a finding (`coding-loop/FR-12415/S1`, `S2`). {tokens: 10000} {tier: standard}
  Verify: `mix test test/lagrange/loop/health_pass_delivery_test.exs` in `packages/lagrange_loop`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex -- the roles are not compared, as before
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs -- "a pin that changed no role gives nothing: the scripts are the pin's own"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex -- a git error counts as no difference
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs -- "a stamp the checkout does not know stays an alert"
