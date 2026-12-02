defmodule Lagrange.Observability.EventRowsTest do
  @moduledoc "Every event record is kept as a row once per source and event id (`observability/FR-025`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Event
  alias Lagrange.Observability.Test.Otlp

  setup do
    source =
      Observability.enroll_source!("events-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    %{source: source, token: source.__metadata__.token}
  end

  defp rows(source) do
    Event
    |> Ash.Query.filter(source_id == ^source.id)
    |> Ash.Query.sort(at: :asc)
    |> Ash.read!(authorize?: false)
  end

  defp envelope(id, kind, at, data \\ %{}) do
    %{"id" => id, "kind" => kind, "repo" => "lagrange", "at" => at, "data" => data}
  end

  defp iso(at), do: DateTime.to_iso8601(at)

  @tag scenario: "observability/FR-025/S1"
  test "a replayed batch writes no duplicate events", %{source: source, token: token} do
    now = DateTime.utc_now()

    body =
      Otlp.logs(for n <- 1..3, do: envelope("e#{n}", "gate_run", iso(now), %{"n" => n}))

    assert Otlp.post("/logs", token, body, 41).status == 200
    assert Otlp.post("/logs", token, body, 41).status == 200
    assert Otlp.post("/logs", token, body, 42).status == 200

    assert source |> rows() |> Enum.map(& &1.event_id) |> Enum.sort() == ["e1", "e2", "e3"]
  end

  @tag scenario: "observability/FR-025/S2"
  test "events outlive their raw batch", %{source: source, token: token} do
    twenty_days_ago = DateTime.add(DateTime.utc_now(), -20, :day)
    seq = DateTime.to_unix(twenty_days_ago, :microsecond)

    body =
      Otlp.logs([envelope("run-1", "gate_run", iso(twenty_days_ago), %{"gate" => "precommit"})])

    assert Otlp.post("/logs", token, body, seq).status == 200

    now = DateTime.utc_now()

    assert [event] =
             Observability.events(["gate_run"], {DateTime.add(now, -30, :day), now})
             |> Enum.filter(&(&1.source_id == source.id))

    assert event.repo == "lagrange"
    assert event.data == %{"gate" => "precommit"}
  end

  @tag scenario: "observability/FR-025/S3"
  test "a late batch keeps its events and drops the expired one", %{source: source, token: token} do
    now = DateTime.utc_now()
    ten = DateTime.add(now, -10, :day)
    old = DateTime.add(now, -401, :day)

    body =
      Otlp.logs([envelope("young", "gate_run", iso(ten)), envelope("old", "gate_run", iso(old))])

    assert Otlp.post("/logs", token, body, DateTime.to_unix(ten, :microsecond)).status == 200

    assert [%{event_id: "young"}] = rows(source)

    assert Batch
           |> Ash.Query.filter(source_id == ^source.id)
           |> Ash.read!(authorize?: false)
           |> Enum.all?(&(&1.payload["records"] == []))
  end

  @tag scenario: "observability/FR-025/S4"
  test "a malformed time is kept at the batch's time", %{source: source, token: token} do
    noon = DateTime.new!(Date.add(Date.utc_today(), -1), ~T[12:00:00.000000])
    seq = DateTime.to_unix(noon, :microsecond)

    body = Otlp.logs([envelope("bad-at", "step_red", "yesterday")])
    assert Otlp.post("/logs", token, body, seq).status == 200

    assert [%{at: at, estimated: true}] = rows(source)
    assert DateTime.compare(at, noon) == :eq
  end
end
