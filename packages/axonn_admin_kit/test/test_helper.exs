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
  template: Axonn.Platform.Release.Template.files(),
  build:
    AxonnTestKit.Database.mix_build(
      Path.expand("../../../apps/axonn", __DIR__),
      ~w(do axonn.db.roles + axonn.migrate --quiet + axonn.db.own)
    ),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          {Phoenix.PubSub, name: Axonn.Platform.PubSub},
          Supervisor.child_spec({Phoenix.PubSub, name: Axonn.PubSub}, id: Axonn.PubSub),
          {Oban, repo: TestRepo, testing: :manual, queues: false, plugins: false},
          AxonnAdminKit.TestEndpoint,
          {AxonnTestKit.Shares, resources: [admin_port: 1]}
        ],
        strategy: :one_for_one,
        name: AxonnAdminKit.TestSupervisor
      )

    {:ok, _} = Axonn.Platform.Supervisor.start_link()
  end,
  repos: [TestRepo],
  sandbox: :manual
)
