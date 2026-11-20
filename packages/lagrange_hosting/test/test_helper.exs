alias Lagrange.Platform.TestRepo

migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
       lagrange_kernel/test/support lagrange_hosting/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  migrations: migrations,
  oban: [queues: [commands: 1] ++ Lagrange.Hosting.Extension.queues()],
  tiers: [:machine_global, :integration_caddy, :integration_cli, :gateway_wire],
  reaper: Lagrange.Hosting.Suite.SandboxReaper,
  sweeper: Lagrange.Hosting.Suite.DatabaseSweeper,
  after: fn ->
    Application.put_env(
      :lagrange_hosting,
      :sandbox_database,
      TestRepo.config()
      |> Lagrange.Platform.Release.Database.superuser_config(default: "postgres")
      |> Keyword.delete(:database)
      |> Keyword.put(:maintenance_database, "postgres")
    )

    {:ok, _} =
      Supervisor.start_link(
        [
          {Finch, name: Lagrange.Hosting.Routing.CaddyFinch},
          {Registry, keys: :duplicate, name: Lagrange.Hosting.Web.ColdStart.Holds},
          Lagrange.Hosting.CredentialProbe.Secrets,
          {Lagrange.Hosting.Test.Endpoint, secret_key_base: String.duplicate("h", 64)},
          {LagrangeTestKit.Shares,
           resources: elem(Code.eval_file(Path.expand("shares.exs", __DIR__)), 0)}
        ],
        strategy: :one_for_one
      )
  end
)
