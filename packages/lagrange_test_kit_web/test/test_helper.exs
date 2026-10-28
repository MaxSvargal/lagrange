alias Lagrange.Platform.TestRepo

migrations =
  Enum.map(
    ~w(lagrange_platform/priv/repo lagrange_model_access/priv/repo lagrange_engine/priv/repo
       lagrange_observability/priv/repo lagrange_platform/dev/standalone),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

{build_dir, build_args, build_env} =
  Lagrange.Platform.Release.Template.build(migrations, Path.expand("../../../deps", __DIR__))

LagrangeTestKit.start(
  storage:
    {:lagrange_platform, Lagrange.Storage.Filesystem,
     Application.fetch_env!(:lagrange_platform, Lagrange.Storage.Filesystem)[:root]},
  migrations: migrations,
  template:
    Enum.map(
      ~w(packages/lagrange_platform/lib/lagrange/platform_release_database.ex packages/lagrange_platform/lib/mix/tasks/lagrange.db.roles.ex),
      &Path.expand("../../../#{&1}", __DIR__)
    ),
  build: LagrangeTestKit.Database.mix_build(build_dir, build_args, build_env),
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
