## 1. Read-only scope

- [ ] 1.1 Add `access:` to `Lagrange.Scope` constructors and the scope struct, pass it in `get_context/1`, and refuse writes under it in `Lagrange.Resource`; verify `platform/FR-246/S1` to `S3` in `packages/lagrange_kernel/test/lagrange/scope_read_access_test.exs` and `platform/FR-004/S3` unchanged. Oracle: without the option a suspended tenant still gets `{:error, :tenant_suspended}`.
