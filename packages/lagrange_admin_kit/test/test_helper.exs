migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  migrations: migrations,
  oban: [queues: [commands: 1]],
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          LagrangeAdminKit.TestEndpoint,
          {LagrangeTestKit.Shares, resources: [admin_port: 1]}
        ],
        strategy: :one_for_one
      )
  end
)
