# lagrange_storage usage rules

A run's workspace on this host (`Lagrange.Storage`), the object store
(`Lagrange.Storage.Objects`) and a project's assets (`Lagrange.Assets`), as a
`Lagrange.Extension` on `lagrange_kernel`.

- Register `Lagrange.Storage.Extension`; configure it under
  `config :lagrange_storage`, not `config :lagrange_platform`.
- Write a project's bytes through `Lagrange.Assets` (`store_upload/4`,
  `store_referenced/4`, `store_generated/4`); never call
  `Lagrange.Storage.Objects.put/4` yourself. A failed put leaves a
  `:reserved` row on purpose.
- Object keys come from `Lagrange.Storage.Objects.key/1`; never build one from
  strings. A body over `max_bytes/0` is refused, never truncated.
- A run's directory comes from `Lagrange.Storage.Filesystem` under its
  configured `root:`; never join a tenant or run id onto a path yourself.
- Write a run's repository only inside `Lagrange.Storage.Workspace.Session`;
  the `repository_writers` rule refuses a write anywhere else.
- The store has no defaults: an absent store is a named refusal.
