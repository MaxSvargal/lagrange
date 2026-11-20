defmodule Lagrange.Observability.RecordsTest do
  @moduledoc "Kept event records read back by envelope kind, and each record name's count and last time."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch

  defp batch(source, at, records) do
    Ash.create!(
      Batch,
      %{
        source_id: source.id,
        seq: DateTime.to_unix(at, :microsecond),
        payload: %{"kind" => "events", "records" => records}
      },
      action: :receive,
      authorize?: false
    )
  end

  test "events of a kind come back oldest first with their dimensions and data" do
    source = Observability.enroll_source!("records-a", :server, "ops", authorize?: false)
    now = DateTime.utc_now()
    earlier = DateTime.add(now, -120)

    step = fn at, status ->
      %{
        "kind" => "event",
        "repo" => "lagrange",
        "envelope" => %{
          "kind" => "gate_step",
          "at" => DateTime.to_iso8601(at),
          "change" => "c1",
          "data" => %{"step" => "credo", "status" => status}
        }
      }
    end

    batch(source, now, [step.(now, "ok"), %{"kind" => "metric", "name" => "m", "value" => 1}])
    batch(source, earlier, [step.(earlier, "failed")])

    events = Observability.events(["gate_step"], {DateTime.add(now, -600), DateTime.add(now, 1)})

    assert Enum.map(events, & &1.data["status"]) == ["failed", "ok"]
    assert hd(events).repo == "lagrange" and hd(events).change == "c1"
    assert hd(events).source_id == source.id
    assert Observability.events(["loop_turn"], {DateTime.add(now, -600), now}) == []

    counts = Observability.record_counts({DateTime.add(now, -600), DateTime.add(now, 1)})
    assert counts[{:event, "gate_step"}].count == 2
    assert counts[{:metric, "m"}].count == 1
    assert DateTime.diff(counts[{:metric, "m"}].last, now) == 0
  end

  test "a slim read keeps the dimensions and data, not the whole envelope" do
    source = Observability.enroll_source!("records-slim", :server, "ops", authorize?: false)
    now = DateTime.utc_now()

    batch(source, now, [
      %{
        "kind" => "event",
        "repo" => "lagrange",
        "envelope" => %{
          "kind" => "gate_step",
          "at" => DateTime.to_iso8601(now),
          "lane" => "l1",
          "sha" => "abc",
          "data" => %{"status" => "failed"}
        }
      }
    ])

    range = {DateTime.add(now, -60), DateTime.add(now, 1)}
    [full] = Observability.events(["gate_step"], range)
    [slim] = Observability.events(["gate_step"], range, envelope: false)

    assert full.envelope["sha"] == "abc"
    refute Map.has_key?(slim.envelope, "sha")
    assert Map.drop(slim, [:envelope]) == Map.drop(full, [:envelope])
    assert slim.lane == "l1" and slim.repo == "lagrange"
  end

  test "a per-run read keeps one gate_step per run, the compile step first" do
    source = Observability.enroll_source!("records-runs", :server, "ops", authorize?: false)
    now = DateTime.utc_now()
    later = DateTime.add(now, 30)

    step = fn at, lane, name ->
      %{
        "kind" => "event",
        "envelope" => %{
          "kind" => "gate_step",
          "at" => DateTime.to_iso8601(at),
          "lane" => lane,
          "data" => %{"gate" => "precommit", "step" => name, "tree" => "t-#{lane}"}
        }
      }
    end

    run = %{"kind" => "event", "envelope" => %{"kind" => "gate_run", "lane" => "l1"}}

    batch(source, now, [
      step.(now, "l1", "credo"),
      step.(now, "l1", "compile"),
      step.(now, "l1", "format"),
      step.(later, "l1", "format"),
      step.(later, "l1", "credo"),
      step.(now, "l2", "format"),
      run
    ])

    range = {DateTime.add(now, -60), DateTime.add(now, 60)}

    per_run =
      ~w(gate_step gate_run)
      |> Observability.events(range, steps: :per_run)
      |> Enum.map(&{&1.kind, &1.lane, &1.data["step"]})
      |> Enum.sort()

    assert per_run == [
             {"gate_run", "l1", nil},
             {"gate_step", "l1", "compile"},
             {"gate_step", "l1", "credo"},
             {"gate_step", "l2", "format"}
           ]

    assert length(Observability.events(["gate_step"], range)) == 6
  end

  test "each source's host and repositories come from its records" do
    dev1 = Observability.enroll_source!("records-dev1", :server, "ops", authorize?: false)

    resher =
      Observability.enroll_source!("records-dev1-resher", :server, "ops", authorize?: false)

    now = DateTime.utc_now()

    metric = %{
      "kind" => "metric",
      "name" => "m",
      "value" => 1,
      "attributes" => %{"host.name" => "dev1.example"}
    }

    batch(dev1, now, [
      metric,
      %{"kind" => "event", "repo" => "lagrange", "envelope" => %{"kind" => "gate_step"}}
    ])

    batch(resher, now, [
      %{"kind" => "state", "repo" => "resher", "subject" => "s", "value" => %{}}
    ])

    sources = Observability.record_sources(DateTime.add(now, -60))

    assert sources[dev1.id] == %{host: "dev1.example", repos: ["lagrange"]}
    assert sources[resher.id] == %{host: nil, repos: ["resher"]}
  end

  test "a backlog sent now counts at the time its records happened" do
    source = Observability.enroll_source!("records-b", :server, "ops", authorize?: false)
    now = DateTime.utc_now()
    then = DateTime.add(now, -2 * 86_400)

    batch(source, now, [
      %{
        "kind" => "event",
        "envelope" => %{"kind" => "gate_step", "at" => DateTime.to_iso8601(then)}
      },
      %{
        "kind" => "metric",
        "name" => "m",
        "time" => DateTime.to_unix(then, :nanosecond),
        "value" => 1
      }
    ])

    hour = {DateTime.add(now, -3600), DateTime.add(now, 1)}
    week = {DateTime.add(now, -7 * 86_400), DateTime.add(now, 1)}

    assert Observability.events(["gate_step"], hour) == []
    assert [%{at: at}] = Observability.events(["gate_step"], week)
    assert DateTime.compare(at, then) == :eq

    assert Observability.record_counts(hour) == %{}
    counts = Observability.record_counts(week)
    assert counts[{:event, "gate_step"}].count == 1
    assert counts[{:metric, "m"}].count == 1
    assert DateTime.diff(counts[{:metric, "m"}].last, then) == 0
  end
end
