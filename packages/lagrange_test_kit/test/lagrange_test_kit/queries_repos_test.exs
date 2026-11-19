defmodule LagrangeTestKit.QueriesReposTest do
  @moduledoc "`testing/FR-025`: with no repos given to the suite, the queries captured are those of each loaded application's `:ecto_repos`."
  # guards: LagrangeTestKit.Queries, the default query events come from each loaded app's :ecto_repos
  # Sync: persistent_term -- the cases erase the suite's query events, which every capture reads.
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Queries

  @app :kit_queries_repos_fixture
  @event [:kit_queries_repos_fixture, :repo, :query]

  defmodule Repo do
    @moduledoc false
    def config, do: [telemetry_prefix: [:kit_queries_repos_fixture, :repo]]
  end

  setup do
    suite = :persistent_term.get(Queries, nil)
    :persistent_term.erase(Queries)

    :ok =
      :application.load(
        {:application, @app, [description: ~c"fixture", vsn: ~c"0.1.0", modules: [], env: []]}
      )

    on_exit(fn ->
      _unloaded = :application.unload(@app)
      if suite, do: :persistent_term.put(Queries, suite)
    end)
  end

  defp captured,
    do:
      Queries.capture_queries(fn ->
        :telemetry.execute(@event, %{}, %{query: "SELECT 1", source: nil, params: []})
      end)

  test "an app's :ecto_repos set for the test are the repos whose queries are captured" do
    LagrangeTestKit.Config.with_config(@app, ecto_repos: [Repo])
    assert captured() == ["SELECT 1"]
  end

  test "an app that sets no :ecto_repos adds no repo" do
    assert captured() == []
  end
end
