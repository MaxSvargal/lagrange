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
  template: Lagrange.Platform.Release.Template.files(),
  build: LagrangeTestKit.Database.mix_build(build_dir, build_args, build_env),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          {Phoenix.PubSub, name: Lagrange.Platform.PubSub},
          Supervisor.child_spec({Phoenix.PubSub, name: LagrangeAdminKit.TestPubSub},
            id: LagrangeAdminKit.TestPubSub
          ),
          {Oban, repo: TestRepo, testing: :manual, queues: false, plugins: false},
          LagrangeAdminKit.TestEndpoint,
          {LagrangeTestKit.Shares, resources: [admin_port: 1]}
        ],
        strategy: :one_for_one,
        name: LagrangeAdminKit.TestSupervisor
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()

    {:ok, _} =
      Supervisor.start_link(Lagrange.Storage.Extension.children([]), strategy: :one_for_one)
  end,
  repos: [TestRepo],
  sandbox: :manual
)
