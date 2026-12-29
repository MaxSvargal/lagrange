## 1. The serial tests

- [ ] 1.1 Set `async: true` in the seven files whose reason for a serial run is gone. {tokens: 8000} {tier: standard} {no-behavior: only the schedule of existing tests changes}
  Verify: `mix test` on the seven files is green in `packages/lagrange_billing`, `packages/lagrange_storage` and `packages/lagrange_model_access`.
