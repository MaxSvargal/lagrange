alias Axonn.Platform.TestRepo

{:ok, _} = TestRepo.start_link()

TestRepo
|> Ecto.Migrator.run(
  Enum.map(
    ~w(packages/axonn_platform packages/axonn_model_access packages/axonn_engine apps/axonn),
    &Path.expand("../../../#{&1}/priv/repo/migrations", __DIR__)
  ),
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
      {Oban, oban},
      Axonn.TestKitWeb.Fixture.Endpoint
    ],
    strategy: :one_for_one,
    name: Axonn.TestKitWeb.TestSupervisor
  )

{:ok, _} = Axonn.Platform.Supervisor.start_link()
{:ok, _} = Axonn.Engine.Supervisor.start_link()

Axonn.TestKit.start(repos: [TestRepo], sandbox: :manual)
