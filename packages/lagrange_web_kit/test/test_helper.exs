alias Lagrange.Platform.TestRepo

migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

{build_dir, build_args, build_env} =
  Lagrange.Platform.Release.Template.build(migrations, Path.expand("../../../deps", __DIR__))

LagrangeTestKit.start(
  storage:
    {:lagrange_storage, Lagrange.Storage.Filesystem,
     Application.fetch_env!(:lagrange_storage, Lagrange.Storage.Filesystem)[:root]},
  objects: {:lagrange_storage, Lagrange.Storage.Objects},
  migrations: migrations,
  template: Lagrange.Platform.Release.Template.files(),
  build: LagrangeTestKit.Database.mix_build(build_dir, build_args, build_env),
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          TwMerge.Cache,
          {Phoenix.PubSub, name: LagrangeWebKit.PubSub},
          Supervisor.child_spec({Phoenix.PubSub, name: Lagrange.Platform.PubSub},
            id: Lagrange.Platform.PubSub
          ),
          {Oban, repo: TestRepo, testing: :manual, queues: false, plugins: false},
          {LagrangeWebKit.TestEndpoint,
           secret_key_base: String.duplicate("k", 64),
           live_view: [signing_salt: "kit-test-lv"],
           pubsub_server: LagrangeWebKit.PubSub}
        ],
        strategy: :one_for_one
      )

    {:ok, _} = Lagrange.Platform.Supervisor.start_link()

    {:ok, _} =
      Supervisor.start_link(Lagrange.Storage.Extension.children([]), strategy: :one_for_one)
  end,
  repos: [TestRepo],
  sandbox: :manual
)

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
