migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_model_access/priv/repo lagrange_engine/priv/repo
       lagrange_kernel/dev/standalone lagrange_kernel/test/support
       lagrange_web_kit/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  objects: {:lagrange_storage, Lagrange.Storage.Objects},
  migrations: migrations,
  oban: [queues: [commands: 1]],
  after: fn ->
    {:ok, _} =
      Supervisor.start_link(
        [
          TwMerge.Cache,
          {Phoenix.PubSub, name: LagrangeWebKit.PubSub},
          {LagrangeWebKit.TestEndpoint,
           secret_key_base: String.duplicate("k", 64),
           live_view: [signing_salt: "kit-test-lv"],
           pubsub_server: LagrangeWebKit.PubSub},
          {LagrangeWeb.Test.ScreenEndpoint,
           secret_key_base: String.duplicate("s", 64),
           live_view: [signing_salt: "screen-test-lv"],
           pubsub_server: LagrangeWebKit.PubSub}
        ],
        strategy: :one_for_one
      )
  end
)

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
