%{
  extension: Lagrange.Hosting.Extension,
  roles: [
    {"builder_storage", ~w(storage builder_storage)},
    {"sandbox_prewarm", ~w(runtime sandbox_prewarm)},
    {"builder_platform", ~w(platform builder_platform)},
    {"registry", ~w(registry)}
  ],
  parts: %{"confinement" => ["sandbox_confinement"], "databases" => ["sandbox_databases"]}
}
