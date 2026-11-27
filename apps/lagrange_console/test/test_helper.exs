migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_engine/priv/repo lagrange_observability/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support),
    &Path.expand("../../../packages/#{&1}/migrations", __DIR__)
  ) ++ [Path.expand("../priv/repo/migrations", __DIR__)]

LagrangeTestKit.start_platform(
  product: LagrangeConsole.Product,
  migrations: migrations,
  oban: [queues: [commands: 1]],
  after: fn ->
    {:ok, _} = Supervisor.start_link([LagrangeConsoleWeb.Endpoint], strategy: :one_for_one)
  end
)
