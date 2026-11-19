defmodule Lagrange.Observability.IngestTest do
  @moduledoc "One ingest takes OTLP JSON once per batch and keeps records in one shape (`observability/FR-015`, `FR-023`)."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Test.Otlp

  setup do
    source =
      Observability.enroll_source!("ingest-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    test = self()
    handler = "ingest-#{inspect(test)}"

    :telemetry.attach(
      handler,
      [:lagrange, :ingest, :batch],
      fn _event, measurements, %{source: name}, _ ->
        if name == source.name, do: send(test, {:ingest, measurements})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
    %{source: source, token: source.__metadata__.token}
  end

  defp records(source) do
    Batch
    |> Ash.read!(authorize?: false)
    |> Enum.filter(&(&1.source_id == source.id))
    |> Enum.flat_map(& &1.payload["records"])
  end

  @tag scenario: "observability/FR-023/S1"
  test "a host metric keeps its standard name", %{source: source, token: token} do
    body =
      Otlp.metrics([
        {"system.cpu.utilization", "1", 0.25, %{}},
        {"system.filesystem.usage", "By", 1024.0, %{"system.filesystem.mountpoint" => "/"}}
      ])

    assert Otlp.post("/metrics", token, body, 1).status == 200

    assert [cpu, disk] = records(source)
    assert %{"kind" => "metric", "name" => "system.cpu.utilization", "unit" => "1"} = cpu
    assert %{"kind" => "metric", "name" => "system.filesystem.usage", "unit" => "By"} = disk

    for record <- [cpu, disk] do
      assert record["source"] == source.id
      assert Enum.all?(~w(repo person account change task lane), &is_nil(record[&1]))
    end

    assert_received {:ingest, %{unnamed: 0}}
  end

  @tag scenario: "observability/FR-023/S2"
  test "a name outside both namespaces is kept and flagged", %{source: source, token: token} do
    assert Otlp.post("/metrics", token, Otlp.metrics([{"cpu_pct", "%", 3.0, %{}}]), 2).status ==
             200

    assert [%{"kind" => "metric", "name" => "cpu_pct"}] = records(source)
    assert_received {:ingest, %{unnamed: 1}}
  end

  @tag scenario: "observability/FR-015/S1"
  test "a repeated batch is kept once", %{source: source, token: token} do
    body = Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}])

    assert Otlp.post("/metrics", token, body, 41).status == 200
    assert Otlp.post("/metrics", token, body, 41).status == 200

    assert [_one] = records(source)
  end

  @tag scenario: "observability/FR-015/S2"
  test "a path attribute is dropped, not refused", %{source: source, token: token} do
    body =
      Otlp.metrics(
        [
          {"process.cpu.time", "s", 1.0,
           %{"process.executable.path" => "/usr/bin/beam", "host.name" => "dev1"}}
        ],
        %{}
      )

    assert Otlp.post("/metrics", token, body, 3).status == 200

    assert [%{"attributes" => attributes}] = records(source)
    assert attributes == %{"host.name" => "dev1"}
    assert [%Batch{dropped_attributes: 1}] = Ash.read!(Batch, authorize?: false)
    assert_received {:ingest, %{dropped_attributes: 1}}
  end

  @tag scenario: "observability/FR-015/S3"
  @tag config: [lagrange_observability: [ingest_limit: 200]]
  test "an oversized batch is refused with its limit", %{source: source, token: token} do
    big = Otlp.metrics(for i <- 1..10, do: {"system.cpu.utilization", "1", i * 1.0, %{}})

    conn = Otlp.post("/metrics", token, big, 4)

    assert conn.status == 413
    assert conn.resp_body =~ "200 bytes"
    assert records(source) == []

    source = Ash.get!(Observability.Source, source.id, authorize?: false)
    assert source.revoked_at == nil
    assert Observability.source_status(source) == :online
  end

  test "a malformed batch is kept with its malformed parts dropped and counted", %{
    source: source,
    token: token
  } do
    body = %{
      "resourceMetrics" => [
        "not a resource",
        %{
          "resource" => "not a map",
          "scopeMetrics" => [
            %{
              "metrics" => [
                7,
                %{
                  "name" => %{"not" => "a name"},
                  "unit" => 3,
                  "gauge" => %{
                    "dataPoints" => [
                      "not a point",
                      %{
                        "asInt" => true,
                        "timeUnixNano" => [],
                        "attributes" => [%{"value" => Otlp.any(1)}, "x", %{"key" => 5}]
                      }
                    ]
                  }
                }
              ]
            }
          ]
        }
      ]
    }

    assert Otlp.post("/metrics", token, body, 6).status == 200
    assert [%{"name" => "", "unit" => "", "value" => nil, "time" => nil}] = records(source)
    assert_received {:ingest, %{dropped_attributes: 3, unnamed: 1}}

    source = Ash.get!(Observability.Source, source.id, authorize?: false)
    assert %{dropped_attributes: 3, unnamed_metrics: 1} = source
  end

  test "a replayed batch counts once on its source", %{source: source, token: token} do
    body = Otlp.metrics([{"cpu_pct", "%", 1.0, %{"process.executable.path" => "/bin/x"}}])

    assert Otlp.post("/metrics", token, body, 7).status == 200
    assert Otlp.post("/metrics", token, body, 7).status == 200

    assert_received {:ingest, _}
    refute_received {:ingest, _}

    source = Ash.get!(Observability.Source, source.id, authorize?: false)
    assert %{dropped_attributes: 1, unnamed_metrics: 1} = source
  end

  defmodule Router do
    use Plug.Router

    plug(Plug.Parsers, parsers: [:json], json_decoder: JSON)
    plug(:match)
    plug(:dispatch)

    forward("/observe/v1", to: Lagrange.Observability.Ingest)
  end

  @tag config: [lagrange_observability: [ingest_limit: 400]]
  test "behind a router a parsed body keeps the limit", %{source: source, token: token} do
    send = fn body, length ->
      Plug.Test.conn(:post, "/observe/v1/metrics", JSON.encode!(body))
      |> Plug.Conn.put_req_header("content-type", "application/json")
      |> Plug.Conn.put_req_header("authorization", "Bearer " <> token)
      |> then(&if length, do: Plug.Conn.put_req_header(&1, "content-length", length), else: &1)
      |> Router.call(Router.init([]))
    end

    small = Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}], %{})
    big = Otlp.metrics(for i <- 1..10, do: {"system.cpu.utilization", "1", i * 1.0, %{}})

    assert send.(small, nil).status == 200
    assert send.(big, nil).status == 413
    assert send.(big, "not a number").status == 413
    assert [_one] = records(source)
  end

  test "a text log body is dropped and counted; a map body is an event", %{
    source: source,
    token: token
  } do
    body = %{
      "resourceLogs" => [
        %{
          "scopeLogs" => [
            %{
              "logRecords" => [
                %{"body" => Otlp.any("free text")},
                %{
                  "body" => Otlp.any(%{"kind" => "verdict", "repo" => "lagrange"}),
                  "attributes" => Otlp.attributes(%{})
                },
                %{
                  "body" => Otlp.any(%{"open" => 2}),
                  "attributes" =>
                    Otlp.attributes(%{"lagrange.kind" => "state", "lagrange.subject" => "holds"})
                }
              ]
            }
          ]
        }
      ]
    }

    assert Otlp.post("/logs", token, body, 5).status == 200

    assert [%{"kind" => "event", "envelope" => nil}, event, state] = records(source)

    assert %{"kind" => "event", "repo" => "lagrange", "envelope" => %{"kind" => "verdict"}} =
             event

    assert %{"kind" => "state", "subject" => "holds", "value" => %{"open" => 2}} = state
    assert_received {:ingest, %{dropped_attributes: 1}}
  end
end
