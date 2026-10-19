alias Axonn.Platform.TestRepo

{:ok, _} = TestRepo.start_link()

TestRepo
|> Ecto.Migrator.run(
  Path.expand("../../../apps/axonn/priv/repo/migrations", __DIR__),
  :up,
  all: true,
  log: false
)

oban =
  AshOban.config([Axonn.Engine],
    repo: TestRepo,
    engine: Axonn.Tenancy.FairEngine,
    testing: :manual,
    queues: Axonn.Engine.Config.queues(),
    plugins: [{Oban.Plugins.Cron, []}]
  )

{:ok, _} =
  Supervisor.start_link(
    [
      {Phoenix.PubSub, name: Axonn.Platform.PubSub},
      {Oban, oban}
    ],
    strategy: :one_for_one,
    name: Axonn.Engine.TestSupervisor
  )

{:ok, _} = Axonn.Platform.Supervisor.start_link()
{:ok, _} = Axonn.Engine.Supervisor.start_link()

ExUnit.start()
Axonn.TestKit.IdleDb.attach([TestRepo])

Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
