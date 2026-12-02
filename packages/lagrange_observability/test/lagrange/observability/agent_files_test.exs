defmodule Lagrange.Observability.AgentFilesTest do
  @moduledoc "One agent per machine forwards every events file on it under one source (`observability/FR-029`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.Agent
  alias Lagrange.Observability.Event
  alias Lagrange.Observability.Test.Otlp

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup_all do
    Mix.ensure_application!(:os_mon)
    Agent.Sampler.start()
  end

  @tag scenario: "observability/FR-029/S1"
  test "two repositories on one machine are one source", %{tmp_dir: tmp} do
    source =
      Observability.enroll_source!("dev1-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    token = source.__metadata__.token
    test = self()

    local = fn kind, body, seq ->
      send(test, {:sent, kind})
      %{status: status} = Otlp.post("/" <> kind, token, body, seq)
      if status == 200, do: :ok, else: {:error, {:status, status}}
    end

    lagrange = Path.join(tmp, "lagrange.jsonl")
    resher = Path.join(tmp, "resher.jsonl")
    now = DateTime.utc_now()

    for {path, repo} <- [{lagrange, "lagrange"}, {resher, "resher"}] do
      row = %{
        "id" => "#{repo}-1",
        "at" => DateTime.to_iso8601(now),
        "repo" => repo,
        "kind" => "gate_run",
        "data" => %{"gate" => "precommit"}
      }

      File.write!(path, JSON.encode!(row) <> "\n")
    end

    config = Agent.config(dir: Path.join(tmp, "state"), send: local, events: [lagrange, resher])
    Agent.tick(config, now)

    assert [:metrics] == for({:sent, "metrics"} <- collect(), do: :metrics)

    events =
      Event
      |> Ash.Query.filter(source_id == ^source.id)
      |> Ash.read!(authorize?: false)

    assert events |> Enum.map(&{&1.event_id, &1.repo}) |> Enum.sort() ==
             [{"lagrange-1", "lagrange"}, {"resher-1", "resher"}]
  end

  defp collect do
    receive do
      {:sent, kind} -> [{:sent, kind} | collect()]
    after
      0 -> []
    end
  end
end
