alias Lagrange.Platform.TestRepo

LagrangeTestKit.start(
  storage:
    {:lagrange_platform, Lagrange.Storage.Filesystem,
     Application.fetch_env!(:lagrange_platform, Lagrange.Storage.Filesystem)[:root]},
  migrations:
    Enum.map(
      ~w(packages/lagrange_platform packages/lagrange_model_access packages/lagrange_engine apps/axonn),
      &Path.expand("../../../#{&1}/priv/repo/migrations", __DIR__)
    ),
  template:
    Enum.map(
      ~w(packages/lagrange_platform/lib/lagrange/platform_release_database.ex packages/lagrange_platform/lib/mix/tasks/lagrange.db.roles.ex),
      &Path.expand("../../../#{&1}", __DIR__)
    ),
  build:
    LagrangeTestKit.Database.mix_build(
      Path.expand("../../../apps/axonn", __DIR__),
      ~w(do lagrange.db.roles + lagrange.migrate --quiet + lagrange.db.own)
    ),
  after: fn ->
    oban =
      AshOban.config([Lagrange.Engine],
        repo: TestRepo,
        engine: Lagrange.Tenancy.FairEngine,
        testing: :manual,
        queues: Lagrange.Engine.Config.queues(),
        plugins: [{Oban.Plugins.Cron, []}]
      )

    {:ok, _} =
      Supervisor.start_link(
        [
          {Phoenix.PubSub, name: Lagrange.Platform.PubSub},
          {Oban, oban},
          Lagrange.TestKitWeb.Fixture.Endpoint
        ],
        strategy: :one_for_one,
        name: Lagrange.TestKitWeb.TestSupervisor
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()
    {:ok, _} = Lagrange.Engine.Supervisor.start_link()
  end,
  repos: [TestRepo],
  sandbox: :manual
)
