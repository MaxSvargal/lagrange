ExUnit.start()

{:ok, _} =
  Supervisor.start_link(
    [
      TwMerge.Cache,
      {Phoenix.PubSub, name: LagrangeWebKit.PubSub},
      {LagrangeWebKit.TestEndpoint,
       secret_key_base: String.duplicate("k", 64),
       live_view: [signing_salt: "kit-test-lv"],
       pubsub_server: LagrangeWebKit.PubSub}
    ],
    strategy: :one_for_one
  )

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
