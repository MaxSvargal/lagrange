alias Axonn.Resource.TestRepo

host = System.get_env("AXONN_TEST_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost")
port = System.get_env("AXONN_TEST_DB_PORT") || System.get_env("AXONN_DB_PORT", "5434")
user = System.get_env("AXONN_DB_SUPERUSER", "postgres")
password = System.get_env("AXONN_DB_SUPERPASS", "postgres")
database = "axonn_resource_test#{System.get_env("MIX_TEST_PARTITION")}"

url =
  System.get_env("DATABASE_URL") ||
    "ecto://#{user}:#{password}@#{host}:#{port}/#{database}"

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
