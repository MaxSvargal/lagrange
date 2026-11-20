defmodule LagrangeConsoleWeb.Fixtures do
  @moduledoc "Sources, their batches, rollups and reported states, written as the platform's ingest writes them."
  alias Lagrange.Observability
  alias Lagrange.Observability.{Batch, State}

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
    Batch
    |> Ash.Changeset.for_create(
      :receive,
      %{
        source_id: source.id,
        seq: DateTime.to_unix(at, :microsecond) + rem(System.unique_integer([:positive]), 1000),
        payload: %{
          "kind" => "events",
          "records" => [
            Map.merge(dims, %{
              "kind" => "event",
              "envelope" =>
                Map.merge(dims, %{"kind" => kind, "at" => DateTime.to_iso8601(at), "data" => data})
            })
          ]
        }
      },
      authorize?: false
    )
    |> Ash.create!()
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
