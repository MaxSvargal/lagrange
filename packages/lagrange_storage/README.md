# lagrange_storage

A run's workspace on this host (`Lagrange.Storage`), the object store
(`Lagrange.Storage.Objects`) and a project's assets (`Lagrange.Assets`), as a
`Lagrange.Extension` on `lagrange_kernel`. `Lagrange.Storage.Extension`
contributes the workspace session registry, the assets domain, its migrations
and its boot checks; `Lagrange.Platform.Application.children/3` starts
`Lagrange.Storage.Repository.Guard` first when storage is registered.

`mix igniter.install lagrange_storage` adds it to a product: the dependency, the
`extensions` entry and its config keys with defaults.

```elixir
# mix.exs
{:lagrange_storage, path: "../../packages/lagrange_storage", env: Mix.env()}
```

```elixir
# config/config.exs
config :lagrange_storage, ash_domains: [Lagrange.Assets]
config :lagrange_storage, Lagrange.Assets.Asset, project_resource: MyApp.Projects.Project

# config/runtime.exs
config :lagrange_storage, Lagrange.Storage.Filesystem, root: "/srv/my_app/tenants"
config :lagrange_storage, Lagrange.Storage.Objects, endpoint: ..., bucket: ...
```

Keys still set under `:lagrange_platform` are read for one more pin, with a
boot warning per key.
