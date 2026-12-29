## 1. The defect is fixed, the rewrite is dropped

- [x] 1.1 The defect the proposal names is fixed on main since 8eade40146: the derived another-tenant read first shows that the row's own tenant sees it (`another_tenant_kind_test.exs`). Folding the two hand checks into it is dropped: they check declarations and row-level security that the derived examples do not draw, and one implementation would leave tenant isolation with a single oracle. {no-behavior: a record of landed work; no code changes here}
