defmodule Lagrange.Observability.LanesTest do
  @moduledoc "An orchestrator machine's gatehouse events become one state per lane and a median per gate (`monitoring-console/FR-001`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.State
  alias Lagrange.Observability.Test.Otlp

  setup do
    name = "mac-#{System.unique_integer([:positive])}"
    source = Observability.enroll_source!(name, :orchestrator, "max", authorize?: false)
    %{source: source, token: source.__metadata__.token}
  end

  defp event(kind, lane, at, data, actor \\ "orchestrator") do
    %{
      "body" =>
        Otlp.any(%{
          "kind" => kind,
          "repo" => "lagrange",
          "lane" => lane,
          "actor" => actor,
          "sha" => "abc",
          "at" => at,
          "data" => data
        })
    }
  end

  defp post(token, records, seq) do
    body = %{"resourceLogs" => [%{"scopeLogs" => [%{"logRecords" => records}]}]}
    assert Otlp.post("/logs", token, body, seq).status == 200
  end

  defp value(kind, key) do
    State
    |> Ash.Query.filter(subject_kind == ^kind and subject_key == ^key)
    |> Ash.read_one!(authorize?: false)
    |> then(&(&1 && &1.value))
  end

  @tag scenario: "observability/FR-022/S6"
  test "a lane holds the gate running in it from its first step until the gate ends",
       %{
         source: source,
         token: token
       } do
    key = "#{source.name}/lagrange/lane/a"
    step = %{"gate" => "precommit", "step" => "credo", "seconds" => 4.0, "status" => "ok"}

    post(
      token,
      [
        event("gate_step", "lane/a", "2026-11-20T10:00:10Z", step),
        event("gate_step", "lane/a", "2026-11-20T10:00:20Z", %{step | "step" => "format"}),
        event("gate_step", "main", "2026-11-20T10:00:20Z", step),
        event("gate_step", "lane/b", "2026-11-20T10:00:20Z", step, "loop")
      ],
      1
    )

    assert %{"status" => "running", "gate" => "precommit", "since" => "2026-11-20T10:00:06Z"} =
             value("lane.run", key)

    assert value("lane.run", "#{source.name}/lagrange/main") == nil
    assert value("lane.run", "#{source.name}/lagrange/lane/b") == nil

    post(
      token,
      [
        event("gate_run", "lane/a", "2026-11-20T10:05:00Z", %{
          "gate" => "precommit",
          "status" => "passed",
          "seconds" => 300.0
        })
      ],
      2
    )

    assert %{"gate" => nil, "last" => "precommit passed", "since" => "2026-11-20T10:05:00Z"} =
             value("lane.run", key)

    assert %{"seconds" => 300.0} = value("gate.median", "#{source.name}/precommit")
  end

  test "a gate's median is of its last 5 passed runs", %{source: source, token: token} do
    runs =
      for {seconds, i} <- Enum.with_index([100.0, 900.0, 200.0, 300.0, 400.0, 500.0]) do
        event("gate_run", "main", "2026-11-20T10:0#{i}:00Z", %{
          "gate" => "prepush",
          "status" => "passed",
          "seconds" => seconds
        })
      end

    post(token, runs, 1)

    assert %{"seconds" => 400.0, "recent" => [900.0, 200.0, 300.0, 400.0, 500.0]} =
             value("gate.median", "#{source.name}/prepush")
  end
end
