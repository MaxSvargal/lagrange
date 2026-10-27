alias Axonn.Platform.TestRepo

AxonnTestKit.start(
  storage:
    {:axonn, Axonn.Storage.Filesystem,
     Application.fetch_env!(:axonn_platform, Axonn.Storage.Filesystem)[:root]},
  migrations:
    Enum.map(
      ~w(packages/axonn_platform packages/axonn_model_access packages/axonn_engine apps/axonn),
      &Path.expand("../../../#{&1}/priv/repo/migrations", __DIR__)
    ),
  template:
    Enum.map(
      ~w(packages/axonn_platform/lib/axonn/platform_release_database.ex packages/axonn_platform/lib/mix/tasks/axonn.db.roles.ex),
      &Path.expand("../../../#{&1}", __DIR__)
    ),
  build:
    AxonnTestKit.Database.mix_build(
      Path.expand("../../../apps/axonn", __DIR__),
      ~w(do axonn.db.roles + axonn.migrate --quiet + axonn.db.own)
    ),
  after: fn ->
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
  end,
  repos: [TestRepo],
  sandbox: :manual
)
