gatehouse = Path.expand("../../../_build/test/lib/gatehouse/ebin", __DIR__)

if System.get_env("GATEHOUSE_TEST_PASSES") && File.dir?(gatehouse) do
  Code.prepend_path(gatehouse)
  Gatehouse.Tests.Recorder.attach()
end

case System.get_env("ORDER_CORE_DATABASE_URL") do
  nil ->
    ExUnit.start(exclude: [:postgres])

  url ->
    config = Ecto.Repo.Supervisor.parse_url(url)

    Application.put_env(
      :order_core,
      OrderCore.TestRepo,
      Keyword.merge(config, pool_size: 20, log: false)
    )

    _ = Ecto.Adapters.Postgres.storage_down(config)
    :ok = Ecto.Adapters.Postgres.storage_up(config)
    {:ok, _} = OrderCore.TestRepo.start_link()

    Ecto.Migrator.run(OrderCore.TestRepo, [{1, OrderCore.TestRepo.Migration}], :up,
      all: true,
      log: false
    )

    ExUnit.start()
end
