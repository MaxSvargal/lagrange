defmodule Lagrange.Observability.AgentSummaryTest do
  @moduledoc "The agent sends a run's green steps as one summary (`observability/FR-027`)."
  use ExUnit.Case, async: true

  alias Lagrange.Observability.Agent

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    test = self()

    sink = fn kind, body, _seq ->
      send(test, {:sent, kind, body})
      :ok
    end

    events = Path.join(dir, "events.jsonl")
    File.write!(events, "")

    %{
      config: Agent.config(dir: Path.join(dir, "state"), send: sink, events: events),
      events: events
    }
  end

  # The rows `Gatehouse.Catches.record/4` writes for one run: its steps,
  # its flakes and its `gate_run`, sharing `at`, `repo` and `source`.
  defp step(at, n, step, status, extra \\ %{}) do
    %{
      "v" => 1,
      "id" => "#{step}-#{n}-#{at}",
      "at" => at,
      "repo" => "lagrange",
      "source" => "precommit",
      "lane" => "main",
      "kind" => "gate_step",
      "data" =>
        Map.merge(
          %{"gate" => "precommit", "step" => step, "status" => status, "seconds" => 2.0},
          extra
        )
    }
  end

  defp flake(at, step),
    do: %{
      "id" => "flake-#{step}-#{at}",
      "at" => at,
      "repo" => "lagrange",
      "source" => "precommit",
      "kind" => "step_flake",
      "data" => %{"gate" => "precommit", "step" => step}
    }

  defp run(at),
    do: %{
      "id" => "run-#{at}",
      "at" => at,
      "repo" => "lagrange",
      "source" => "precommit",
      "kind" => "gate_run",
      "data" => %{"gate" => "precommit", "status" => "ok"}
    }

  defp append(events, rows),
    do: File.write!(events, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n")), [:append])

  defp sent(config) do
    Agent.forward(config)
    Agent.flush(config)
    collect()
  end

  defp collect do
    receive do
      {:sent, "logs", body} ->
        rows =
          for resource <- body["resourceLogs"],
              scope <- resource["scopeLogs"],
              log <- scope["logRecords"],
              do: decode(log["body"])

        rows ++ collect()
    after
      0 -> []
    end
  end

  defp decode(%{"kvlistValue" => %{"values" => values}}),
    do: Map.new(values, &{&1["key"], decode(&1["value"])})

  defp decode(%{"arrayValue" => %{"values" => values}}), do: Enum.map(values, &decode/1)
  defp decode(%{"stringValue" => text}), do: text
  defp decode(%{"intValue" => int}), do: String.to_integer(int)
  defp decode(%{"doubleValue" => float}), do: float
  defp decode(%{"boolValue" => bool}), do: bool
  defp decode(%{}), do: nil

  defp now, do: DateTime.to_iso8601(DateTime.utc_now())

  defp counts(rows),
    do:
      for(
        %{"kind" => "gate_steps"} = row <- rows,
        entry <- row["data"]["steps"],
        do: entry["count"]
      )

  @tag scenario: "observability/FR-027/S1"
  test "a green run is two records", %{config: config, events: events} do
    at = now()

    steps =
      for(n <- 1..30, do: step(at, n, "s#{n}", "ok")) ++
        for(n <- 31..33, do: step(at, n, "s#{n}", "cached"))

    append(events, steps ++ [run(at)])

    rows = sent(config)

    assert Enum.map(rows, & &1["kind"]) |> Enum.sort() == ["gate_run", "gate_steps"]
    assert Enum.sum(counts(rows)) == 33
  end

  @tag scenario: "observability/FR-027/S2"
  test "a red and a flaky step stay individual", %{config: config, events: events} do
    at = now()

    append(
      events,
      [step(at, 1, "credo", "failed"), step(at, 2, "dialyzer", "ok")] ++
        for(n <- 3..22, do: step(at, n, "s#{n}", "ok")) ++
        [flake(at, "dialyzer"), run(at)]
    )

    rows = sent(config)
    steps = for %{"kind" => "gate_step"} = row <- rows, do: row["data"]["step"]

    assert Enum.sort(steps) == ["credo", "dialyzer"]
    assert [_flake] = for(%{"kind" => "step_flake"} = row <- rows, do: row)
    assert [summary] = for(%{"kind" => "gate_steps"} = row <- rows, do: row)
    assert Enum.sum(counts([summary])) == 20
    assert [_run] = for(%{"kind" => "gate_run"} = row <- rows, do: row)
  end

  @tag scenario: "observability/FR-027/S3"
  test "a run cut by the read is summarized once", %{config: config, events: events} do
    at = now()
    append(events, for(n <- 1..10, do: step(at, n, "s#{n}", "ok")))

    first = sent(config)

    append(events, for(n <- 11..30, do: step(at, n, "s#{n}", "ok")) ++ [run(at)])
    second = sent(config)

    assert [summary] = for(%{"kind" => "gate_steps"} = row <- first ++ second, do: row)
    assert Enum.sum(counts([summary])) == 30
  end

  test "a summary keeps the measured fields: summed wait and CPU, the max peak" do
    rows =
      Agent.Summary.fold([
        step("t", 1, "credo", "ok", %{"wait_s" => 1.0, "cpu_s" => 3.0, "peak_mb" => 100}),
        step("t", 2, "credo", "ok", %{"wait_s" => 2.0, "cpu_s" => 4.0, "peak_mb" => 300})
      ])

    assert [%{"kind" => "gate_steps", "data" => %{"steps" => [entry]}}] = rows

    assert entry == %{
             "step" => "credo",
             "status" => "ok",
             "count" => 2,
             "seconds" => 4.0,
             "wait_s" => 3.0,
             "cpu_s" => 7.0,
             "peak_mb" => 300
           }
  end
end
