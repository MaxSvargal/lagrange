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
          Supervisor.child_spec({Phoenix.PubSub, name: Axonn.PubSub}, id: Axonn.PubSub),
          {Oban, repo: TestRepo, testing: :manual, queues: false, plugins: false},
          LagrangeAdminKit.TestEndpoint,
          {LagrangeTestKit.Shares, resources: [admin_port: 1]}
        ],
        strategy: :one_for_one,
        name: LagrangeAdminKit.TestSupervisor
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()
  end,
  repos: [TestRepo],
  sandbox: :manual
)
