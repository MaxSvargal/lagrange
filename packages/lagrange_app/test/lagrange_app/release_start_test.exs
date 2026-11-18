defmodule LagrangeApp.ReleaseStartTest do
  @moduledoc "A one-off release command starts the app offline and AshOban accepts it (`deployment/FR-390`)."
  # protects: LagrangeApp.Release.start_offline/2
  # Sync: node_global -- loads and starts one OTP application and the named Oban instance
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias LagrangeApp.Release
  alias LagrangeApp.ReleaseFixture, as: Fixture
  alias LagrangeApp.ReleaseFixture.{Endpoint, Job}

  @app Fixture.app()

  setup_all do
    url = Fixture.database!(Fixture.server!())
    Fixture.load!(Fixture.production(url, 0, false))
    :ok = Fixture.migrate!()
    Fixture.unload()
    %{url: url}
  end

  setup do
    on_exit(&Fixture.unload/0)
  end

  defp without_cron_plugin(env) do
    Keyword.update!(env, Oban, &Keyword.put(&1, :plugins, false))
  end

  @tag scenario: "deployment/FR-390/S1"
  test "a product with an AshOban cron starts offline, with no queue, plugin or leader", %{
    url: url
  } do
    Fixture.load!(Fixture.production(url, 0, false))

    assert {:ok, started} = Release.start_offline(@app)
    assert @app in started
    assert Oban.config().testing == :manual
    assert Oban.config().queues == []
    assert Oban.config().plugins == []
    refute Oban.Peer.leader?(Oban)
  end

  @tag scenario: "deployment/FR-390/S2"
  test "a job inserted during the command is still available once it ends", %{url: url} do
    Fixture.load!(Fixture.production(url, 0, false))
    {:ok, _started} = Release.start_offline(@app)

    {:ok, job} = Oban.insert(Job.new(%{}))
    :ok = Application.stop(@app)

    assert %{rows: [["available"]]} =
             Fixture.query!(url, "SELECT state::text FROM oban_jobs WHERE id = $1", [job.id])
  end

  @tag scenario: "deployment/FR-390/S3"
  test "with the server on in the runtime config, the endpoint does not take the port", %{
    url: url
  } do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    Fixture.load!(Fixture.production(url, port, true))

    assert {:ok, _started} = Release.start_offline(@app)
    assert Application.get_env(@app, Endpoint)[:server] == false
    assert :inet.port(socket) == {:ok, port}
  end

  @tag scenario: "deployment/FR-390/S4"
  test "plugins false is the cron failure, and the kit does not set it", %{url: url} do
    Fixture.load!(without_cron_plugin(Fixture.production(url, 0, false)))

    capture_log(fn ->
      assert {:error, reason} = Application.ensure_all_started(@app)
      assert inspect(reason) =~ "Must configure cron"
    end)

    Fixture.unload()
    Fixture.load!(Fixture.production(url, 0, false))
    {:ok, _started} = Release.start_offline(@app)
    oban = Application.get_env(@app, Oban)

    refute oban[:plugins] == false
    refute oban[:queues] == false
  end

  test "an application already started keeps its own settings", %{url: url} do
    Fixture.load!(Fixture.production(url, 0, false))
    {:ok, _started} = Application.ensure_all_started(@app)

    assert {:ok, []} = Release.start_offline(@app)
    assert Application.get_env(@app, Oban)[:testing] == nil
    assert Oban.config().testing == :disabled
  end

  test "a product's own override is merged with the kit's", %{url: url} do
    Fixture.load!(Fixture.production(url, 0, false))

    {:ok, _started} =
      Release.start_offline(@app, overrides: [{Fixture.Repo, [pool_size: 1]}])

    assert Application.get_env(@app, Fixture.Repo)[:pool_size] == 1
    assert Application.get_env(@app, Fixture.Repo)[:url] == url
  end
end
