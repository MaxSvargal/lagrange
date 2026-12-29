defmodule Lagrange.Observability.IngestLogTest do
  @moduledoc "The ingest logs a batch as one line without its records (`observability/FR-031`)."
  use Lagrange.Observability.DataCase,
    async: false,
    reason: "the test lowers the global Logger level"

  import ExUnit.CaptureLog

  alias Lagrange.Observability
  alias Lagrange.Observability.Test.Otlp

  @tag scenario: "observability/FR-031/S1"
  test "a debug log holds no payload" do
    source =
      Observability.enroll_source!("log-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    now = DateTime.to_iso8601(DateTime.utc_now())

    envelopes =
      for i <- 1..500 do
        %{
          "id" => "log-#{i}",
          "at" => now,
          "kind" => "lane_note",
          "repo" => "lagrange",
          "data" => %{"note" => if(i == 250, do: "marker-7f3a", else: "note #{i}")}
        }
      end

    seq = System.os_time(:microsecond)
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)

    log =
      capture_log([level: :debug], fn ->
        conn = Otlp.post("/logs", source.__metadata__.token, Otlp.logs(envelopes), seq)
        assert conn.status == 200
      end)

    assert [line] = log |> String.split("\n") |> Enum.filter(&(&1 =~ "observe batch"))
    assert line =~ "source=#{source.name}"
    assert line =~ "seq=#{seq}"
    assert line =~ "records=500"
    assert line =~ "status=200"
    refute log =~ "marker-7f3a"

    alone =
      capture_log([level: :debug], fn ->
        envelope = put_in(Enum.at(envelopes, 249), ["id"], "log-alone")
        conn = Otlp.post("/logs", source.__metadata__.token, Otlp.logs([envelope]), seq + 1)
        assert conn.status == 200
      end)

    assert alone =~ "records=1"
    refute alone =~ "marker-7f3a"
  end
end
