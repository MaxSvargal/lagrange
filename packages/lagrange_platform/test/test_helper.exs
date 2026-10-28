alias Lagrange.Platform.TestRepo

LagrangeTestKit.start(
  storage:
    {:lagrange_platform, Lagrange.Storage.Filesystem,
     Application.fetch_env!(:lagrange_platform, Lagrange.Storage.Filesystem)[:root]},
  objects: {:lagrange_platform, Lagrange.Storage.Objects},
  migrations:
    Enum.map(
      ~w(packages/lagrange_platform packages/lagrange_model_access packages/lagrange_engine apps/axonn),
      &Path.expand("../../../#{&1}/priv/repo/migrations", __DIR__)
    ),
  template: Lagrange.Platform.Release.Template.files(),
  build:
    LagrangeTestKit.Database.mix_build(
      Path.expand("../../../apps/axonn", __DIR__),
      ~w(do lagrange.db.roles + lagrange.migrate --quiet + lagrange.db.own)
    ),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          {Phoenix.PubSub, name: Lagrange.Platform.PubSub},
          {Oban, repo: TestRepo, testing: :manual, queues: false, plugins: false}
        ],
        strategy: :one_for_one,
        name: Lagrange.Platform.TestSupervisor
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()
  end,
  repos: [TestRepo],
  sandbox: :manual
)
