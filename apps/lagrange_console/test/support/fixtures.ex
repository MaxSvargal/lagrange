defmodule LagrangeConsoleWeb.Fixtures do
  @moduledoc "Sources, their batches, rollups and reported states, written as the platform's ingest writes them."
  alias Lagrange.Observability
  alias Lagrange.Observability.{Batch, Events, State}

  def source(name, kind \\ :server, owner \\ "ops", interval \\ 10) do
    Observability.enroll_source!(name, kind, owner, %{interval_seconds: interval},
      authorize?: false
    )
  end

  def received(source, at \\ DateTime.utc_now()) do
    source
    |> Ash.Changeset.for_update(:received, %{last_received_at: at}, authorize?: false)
    |> Ash.update!()
  end

  def metrics(source, at, records) do
    Batch
    |> Ash.Changeset.for_create(
      :receive,
      %{
        source_id: source.id,
        seq: DateTime.to_unix(at, :microsecond),
        payload: %{
          "kind" => "metrics",
          "records" =>
            for {name, value, tags} <- records do
              %{
                "kind" => "metric",
                "name" => name,
                "type" => "gauge",
                "time" => DateTime.to_unix(at, :nanosecond),
                "value" => value,
                "attributes" => tags
              }
            end
        }
      },
      authorize?: false
    )
    |> Ash.create!()

    received(source, at)
  end

  def event(source, at, kind, data, dims \\ %{}) do
    seq = DateTime.to_unix(at, :microsecond) + rem(System.unique_integer([:positive]), 1000)

    record =
      Map.merge(dims, %{
        "kind" => "event",
        "envelope" =>
          Map.merge(dims, %{"kind" => kind, "at" => DateTime.to_iso8601(at), "data" => data})
      })

    batch =
      Batch
      |> Ash.Changeset.for_create(
        :receive,
        %{source_id: source.id, seq: seq, payload: %{"kind" => "events", "records" => [record]}},
        authorize?: false
      )
      |> Ash.create!()

    id = "fixture-#{System.unique_integer([:positive])}"
    Events.put(source.id, seq, [put_in(record, ["envelope", "id"], dims["id"] || id)])
    batch
  end

  def turn(source, at, repo, change, tokens, extra \\ %{}) do
    event(
      source,
      at,
      "loop_turn",
      Map.merge(
        %{"input" => tokens, "cache_write" => 0, "cache_read" => 0, "output" => 0},
        extra
      ),
      %{"repo" => repo, "change" => change}
    )
  end

  def days_ago(days), do: DateTime.add(DateTime.utc_now(), -round(days * 86_400))

  def load(source, at \\ DateTime.add(DateTime.utc_now(), -5)) do
    metrics(source, at, [
      {"system.cpu.utilization", 0.42, %{}},
      {"system.memory.usage", 6.0e9, %{"system.memory.state" => "used"}},
      {"system.memory.usage", 2.0e9, %{"system.memory.state" => "free"}},
      {"system.filesystem.usage", 1.2e11, %{"system.filesystem.mountpoint" => "/"}},
      {"system.network.io", 1200, %{}},
      {"system.cpu.logical.count", 16, %{}}
    ])
  end

  def rollup(source, metric, minute, value, tags) do
    Observability.record_rollup!(
      %{
        metric: metric,
        minute: DateTime.truncate(minute, :second),
        node: source.name,
        tags: tags,
        tags_key: tags |> Enum.sort() |> Enum.map_join(",", fn {k, v} -> "#{k}=#{v}" end),
        kind: :gauge,
        count: 1,
        value: value,
        min: value,
        max: value
      },
      authorize?: false
    )
  end

  def state(source, subject, value, at \\ DateTime.utc_now()) do
    [kind, key] = String.split(subject, "/", parts: 2)

    State
    |> Ash.Changeset.for_create(
      :put,
      %{subject_kind: kind, subject_key: key, value: value, source_id: source.id, at: at},
      authorize?: false
    )
    |> Ash.create!()
  end

  @doc "Records that fill every panel of every page: machines reporting and never reported, runs, waits, changes, gate steps, spend and delivery events."
  def everything do
    dev1 = source("dev1") |> received()
    load(dev1)
    source("mac-new", :workstation, "anna")
    dims = %{"repo" => "lagrange", "change" => "c1", "lane" => "lane-1"}

    state(dev1, "loop.slots/lagrange", %{"status" => "known", "slots" => 4})
    state(dev1, "seat.median/prepush", %{"status" => "known", "seconds" => 31 * 60})

    state(dev1, "loop.task_run/t1", %{
      "status" => "running",
      "repo" => "lagrange",
      "change" => "c1",
      "task" => "1.1",
      "since" => ago(900)
    })

    state(dev1, "gate.run/g1", %{
      "status" => "running",
      "repo" => "lagrange",
      "gate" => "precommit",
      "lane" => "lane-1",
      "step" => "credo",
      "since" => ago(60)
    })

    state(dev1, "land.entry/lagrange/land/1", %{
      "status" => "landing",
      "position" => 1,
      "change" => "c1",
      "step" => "prepush",
      "step_at" => ago(600)
    })

    state(dev1, "land.entry/lagrange/lane/b", %{
      "status" => "queued",
      "position" => 2,
      "change" => "c2",
      "step" => nil,
      "step_at" => nil
    })

    state(dev1, "loop.hold/h1", %{
      "status" => "open",
      "repo" => "lagrange",
      "target" => "change:c2",
      "by" => "runner",
      "lifts" => "resume",
      "addressee" => "person",
      "since" => ago(30 * 3600)
    })

    state(dev1, "loop.ask/a1", %{
      "status" => "open",
      "repo" => "lagrange",
      "change" => "c1",
      "task" => "1.1",
      "addressee" => "orchestrator",
      "since" => ago(2 * 3600)
    })

    asked = %{
      "repo" => "lagrange",
      "change" => "c1",
      "addressee" => "person",
      "since" => ago(3 * 3600)
    }

    state(
      dev1,
      "loop.ask/a2",
      Map.put(asked, "status", "open"),
      DateTime.add(DateTime.utc_now(), -3 * 3600)
    )

    state(dev1, "loop.ask/a2", Map.put(asked, "status", "closed"))

    for {name, value} <- [
          {"c1", %{"status" => "in-progress", "ticked" => 2, "estimate" => 80_000}},
          {"c2", %{"status" => "approved", "depends_on" => ["c1"]}},
          {"c3", %{"status" => "draft", "level" => "platform"}},
          {"c0",
           %{"status" => "archived", "ticked" => 5, "spent_tokens" => 90_000, "spent_usd" => 2.5}}
        ] do
      state(
        dev1,
        "openspec.change/lagrange/#{name}",
        Map.merge(
          %{
            "status" => "approved",
            "level" => "product",
            "depends_on" => [],
            "ticked" => 0,
            "total" => 5,
            "estimate" => 50_000,
            "approved_by" => "orchestrator",
            "status_since" => ago(3600)
          },
          value
        )
      )
    end

    turn(dev1, days_ago(1), "lagrange", "c1", 40_000, %{"usd" => 1.5})
    turn(dev1, days_ago(2), "lagrange", "c0", 90_000, %{"usd" => 2.5})

    state(dev1, "account.limit/team-1", %{"status" => "known", "used" => 0.92, "window" => "week"})

    for {step, status, n} <- [{"credo", "failed", 1}, {"credo", "ok", 2}, {"compile", "ok", 3}] do
      event(
        dev1,
        DateTime.add(DateTime.utc_now(), -n * 600),
        "gate_step",
        %{
          "gate" => "precommit",
          "step" => step,
          "status" => status,
          "seconds" => 40,
          "tree" => "t#{n}"
        },
        dims
      )
    end

    event(
      dev1,
      DateTime.add(DateTime.utc_now(), -1200),
      "gate_run",
      %{"gate" => "precommit", "status" => "failed", "failed" => ["credo"]},
      Map.put(dims, "id", "run-1")
    )

    event(
      dev1,
      DateTime.add(DateTime.utc_now(), -900),
      "task_landed",
      %{"repo" => "lagrange", "commit" => "m1", "approved_at" => ago(5 * 3600)},
      Map.put(dims, "task", "1.1")
    )

    event(
      dev1,
      DateTime.add(DateTime.utc_now(), -800),
      "agent_usage",
      %{"model" => "opus-5", "output" => 300_000},
      Map.merge(dims, %{"task" => "1.1", "model" => "opus-5"})
    )

    %{dev1: dev1}
  end

  def text(html, selector) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  def count(html, selector),
    do: html |> LazyHTML.from_document() |> LazyHTML.query(selector) |> Enum.count()

  def ago(seconds), do: DateTime.utc_now() |> DateTime.add(-seconds) |> DateTime.to_iso8601()
end
