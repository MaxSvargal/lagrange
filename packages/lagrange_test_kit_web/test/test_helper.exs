migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support
       lagrange_test_kit_web/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.TestKitWeb.Fixture.Product,
  migrations: migrations,
  oban: [queues: [commands: 1]],
  template:
    Enum.map(
      ~w(packages/lagrange_kernel/lib/lagrange/platform_release_database.ex packages/lagrange_kernel/lib/mix/tasks/lagrange.db.roles.ex),
      &Path.expand("../../../#{&1}", __DIR__)
    ),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          Lagrange.TestKitWeb.Fixture.Endpoint,
          {Phoenix.PubSub, name: Lagrange.TestKitWeb.Fixture.PubSub},
          Lagrange.TestKitWeb.Fixture.ScreenEndpoint
        ],
        strategy: :one_for_one
      )
  end
)
