alias Axonn.Resource.TestRepo

url = System.get_env("DATABASE_URL") || "ecto://postgres:postgres@localhost:5432/axonn_resource_test"

Application.put_env(:axonn_resource, TestRepo,
  url: url,
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10,
  log: false
)

{:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])

case TestRepo.__adapter__().storage_up(TestRepo.config()) do
  :ok -> :ok
  {:error, :already_up} -> :ok
  {:error, reason} -> raise "cannot create the kernel test database: #{inspect(reason)}"
end

{:ok, _} = TestRepo.start_link()
Ecto.Migrator.run(TestRepo, Path.expand("../priv/test_migrations", __DIR__), :up, all: true, log: false)
Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)

ExUnit.start()
