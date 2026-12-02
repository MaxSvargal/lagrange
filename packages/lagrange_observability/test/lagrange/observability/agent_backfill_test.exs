defmodule Lagrange.Observability.AgentBackfillTest do
  @moduledoc "A new events file is sent live first, then its history at a capped rate (`observability/FR-028`)."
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

  setup %{tmp_dir: tmp} do
    test = self()

    collect = fn kind, body, seq ->
      send(test, {:sent, kind, body, seq})
      :ok
    end

    %{collect: collect, events: Path.join(tmp, "events.jsonl"), dir: Path.join(tmp, "state")}
  end

  @tag scenario: "observability/FR-028/S1"
  test "pages fill before the history is sent", %{collect: collect, events: events, dir: dir} do
    now = DateTime.utc_now()
    old = for i <- 1..94_200, do: row("old-#{i}", DateTime.add(now, -40 * 86_400 + i, :second))
    recent = for i <- 1..800, do: row("new-#{i}", DateTime.add(now, -3_600 + i, :second))
    write(events, old ++ recent)

    config = Agent.config(dir: dir, send: collect, events: events, backfill_rate: 1_000)
    Agent.tick(config, now)

    {live, history} = collect() |> ids() |> Enum.split(800)

    assert live == for(i <- 1..800, do: "new-#{i}")
    assert length(history) in 1..1_000
    assert history == for(i <- 1..length(history), do: "old-#{i}")
  end

  @tag scenario: "observability/FR-028/S2"
  test "the backfill ends at the file's start, oldest first, across a restart", %{
    collect: collect,
    events: events,
    dir: dir
  } do
    now = DateTime.utc_now()
    old = for i <- 1..3_000, do: row("old-#{i}", DateTime.add(now, -10 * 86_400 + i, :second))
    write(events, old ++ [row("new-1", now)])

    first = Agent.config(dir: dir, send: collect, events: events, backfill_rate: 1_000)
    Agent.tick(first, now)
    assert ids(collect()) == ["new-1" | for(i <- 1..1_000, do: "old-#{i}")]

    restarted = Agent.config(dir: dir, send: collect, events: events, backfill_rate: 1_000)

    [second, third, fourth] =
      for _interval <- 1..3 do
        Agent.tick(restarted, now)
        collect()
      end

    assert value(second, "lagrange.agent.backfill_rows") > 0
    assert ids(second) ++ ids(third) == for(i <- 1_001..3_000, do: "old-#{i}")
    assert ids(fourth) == []
    assert value(fourth, "lagrange.agent.backfill_rows") == 0
  end

  @tag scenario: "observability/FR-028/S3"
  test "an upgraded agent backfills what it sent before", %{
    events: events,
    dir: dir,
    tmp_dir: tmp
  } do
    source =
      Observability.enroll_source!("dev1-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    token = source.__metadata__.token
    test = self()

    local = fn kind, body, seq ->
      send(test, {:sent, kind, body, seq})
      %{status: status} = Otlp.post("/" <> kind, token, body, seq)
      if status == 200, do: :ok, else: {:error, {:status, status}}
    end

    now = DateTime.utc_now()
    write(events, for(i <- 1..50, do: row("e-#{i}", DateTime.add(now, -50 + i, :second))))

    earlier = Agent.config(dir: Path.join(tmp, "earlier"), send: local, events: events)
    Agent.forward(earlier)
    Agent.flush(earlier)
    assert length(ids(collect())) == 50

    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "offset"), Integer.to_string(File.stat!(events).size))
    upgraded = Agent.config(dir: dir, send: local, events: events)

    sent =
      for _interval <- 1..2 do
        Agent.tick(upgraded, now)
        ids(collect())
      end

    assert Enum.sort(List.flatten(sent)) == Enum.sort(for(i <- 1..50, do: "e-#{i}"))

    held =
      Event
      |> Ash.Query.filter(source_id == ^source.id)
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.event_id)

    assert Enum.sort(held) == Enum.sort(Enum.uniq(held))
    assert length(held) == 50
  end

  defp row(id, at) do
    %{
      "v" => 1,
      "id" => id,
      "at" => DateTime.to_iso8601(at),
      "repo" => "lagrange",
      "kind" => "lane_note",
      "source" => "loop",
      "data" => %{"note" => id}
    }
  end

  defp write(path, rows), do: File.write!(path, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n")))

  defp collect do
    receive do
      {:sent, kind, body, seq} -> [{kind, body, seq} | collect()]
    after
      0 -> []
    end
  end

  defp ids(sent) do
    for {"logs", body, _seq} <- sent,
        resource <- body["resourceLogs"],
        scope <- resource["scopeLogs"],
        log <- scope["logRecords"],
        %{"key" => "id", "value" => %{"stringValue" => id}} <-
          log["body"]["kvlistValue"]["values"],
        do: id
  end

  defp value(sent, name) do
    Enum.find_value(sent, fn
      {"metrics", body, _seq} ->
        Enum.find_value(hd(body["resourceMetrics"])["scopeMetrics"], fn scope ->
          Enum.find_value(scope["metrics"], fn metric ->
            if metric["name"] == name do
              point = hd(metric["gauge"]["dataPoints"])
              point["asDouble"] || String.to_integer(point["asInt"])
            end
          end)
        end)

      _other ->
        nil
    end)
  end
end
