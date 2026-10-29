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
  template: Lagrange.Platform.Release.Template.files(),
  build: LagrangeTestKit.Database.mix_build(build_dir, build_args, build_env),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          {Phoenix.PubSub, name: Lagrange.Platform.PubSub},
          {Finch, name: Lagrange.Hosting.Routing.CaddyFinch},
          {Oban,
           repo: TestRepo,
           engine: Lagrange.Tenancy.FairEngine,
           testing: :manual,
           queues: false,
           plugins: false}
        ],
        strategy: :one_for_one,
        name: Lagrange.Platform.TestSupervisor
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()
  end,
  repos: [TestRepo],
  tiers: [:integration_cli],
  sandbox: :manual
)
