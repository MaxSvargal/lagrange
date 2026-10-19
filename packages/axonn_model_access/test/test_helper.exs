alias Axonn.Platform.TestRepo

{:ok, _} = TestRepo.start_link()

TestRepo
|> Ecto.Migrator.run(
  Path.expand("../../../apps/axonn/priv/repo/migrations", __DIR__),
  :up,
  all: true,
  log: false
)

{:ok, _} =
  Supervisor.start_link(
    [
      {Phoenix.PubSub, name: Axonn.Platform.PubSub},
      {Oban,
       repo: TestRepo,
       engine: Axonn.Tenancy.FairEngine,
       testing: :manual,
       queues: false,
       plugins: false}
    ],
    strategy: :one_for_one,
    name: Axonn.Platform.TestSupervisor
  )

{:ok, _} = Axonn.Platform.Supervisor.start_link()
{:ok, _} = Axonn.ModelAccess.Supervisor.start_link()

ExUnit.start(
  exclude: if(System.get_env("AXONN_INTEGRATION_CLI") == "1", do: [], else: [:integration_cli])
)
Axonn.TestKit.IdleDb.attach([TestRepo])
Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)
if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
