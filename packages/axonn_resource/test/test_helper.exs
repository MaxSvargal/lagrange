alias Axonn.Resource.TestRepo

{:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])

case TestRepo.__adapter__().storage_up(TestRepo.config()) do
  {:error, reason} when reason != :already_up -> raise "kernel test database: #{inspect(reason)}"
  _ -> :ok
end

{:ok, _} = TestRepo.start_link()

migrations = Path.expand("../priv/test_migrations", __DIR__)
Ecto.Migrator.run(TestRepo, migrations, :up, all: true, log: false)

Axonn.TestKit.start(
  repos: [TestRepo],
  after: fn -> Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual) end
)
