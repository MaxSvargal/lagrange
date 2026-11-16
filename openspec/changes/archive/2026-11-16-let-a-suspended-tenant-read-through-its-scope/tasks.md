## 1. Read-only scope

- [x] 1.1 Add `access:` to `Lagrange.Scope` constructors and the scope struct, pass it in `get_context/1`, and refuse writes under it in `Lagrange.Resource`; verify `platform/FR-246/S1` to `S3` in `packages/lagrange_kernel/test/lagrange/scope_read_access_test.exs` and `platform/FR-004/S3` unchanged. Oracle: without the option a suspended tenant still gets `{:error, :tenant_suspended}`.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/validations/read_only_scope.ex -- matched `%{access: :never}` instead of `%{access: :read}` in refuse/1
  Caught-by: packages/lagrange_kernel/test/lagrange/scope_read_access_test.exs:40 -- "a create and an update under a read-only scope are refused and change no row"
