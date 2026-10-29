alias Lagrange.Platform.TestRepo

migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

{build_dir, build_args, build_env} =
  Lagrange.Platform.Release.Template.build(migrations, Path.expand("../../../deps", __DIR__))

LagrangeTestKit.start(
  storage:
    {:lagrange_storage, Lagrange.Storage.Filesystem,
     Application.fetch_env!(:lagrange_storage, Lagrange.Storage.Filesystem)[:root]},
  migrations: migrations,
  template:
    Enum.map(
      ~w(packages/lagrange_kernel/lib/lagrange/platform_release_database.ex packages/lagrange_kernel/lib/mix/tasks/lagrange.db.roles.ex),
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

    {:ok, _} =
      Supervisor.start_link(Lagrange.Storage.Extension.children([]), strategy: :one_for_one)
    {:ok, _} = Lagrange.Engine.Supervisor.start_link()
  end,
  repos: [TestRepo],
  sandbox: :manual
)
