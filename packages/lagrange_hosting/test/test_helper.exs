alias Lagrange.Platform.TestRepo

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  oban: [queues: [commands: 1] ++ Lagrange.Hosting.Extension.queues()],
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
          # `LagrangeTestKit.start/1` starts the shares of test/shares.exs (testing/FR-1620).
          {Lagrange.Hosting.Test.Endpoint, secret_key_base: String.duplicate("h", 64)}
        ],
        strategy: :one_for_one
      )
  end
)
