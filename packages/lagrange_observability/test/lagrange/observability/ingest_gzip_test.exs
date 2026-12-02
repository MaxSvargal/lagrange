defmodule Lagrange.Observability.IngestGzipTest do
  @moduledoc "Request bodies travel gzip-compressed (`observability/FR-030`)."
  use Lagrange.Observability.DataCase, async: true

  import Plug.Conn

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Test.Otlp

  setup do
    source =
      Observability.enroll_source!("gzip-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    %{source: source, token: source.__metadata__.token}
  end

  @tag scenario: "observability/FR-030/S1"
  test "a gzip batch is kept like a plain one", %{source: source, token: token} do
    body = Otlp.metrics([{"system.cpu.utilization", "1", 0.25, %{"cpu" => "0"}}])

    seq = System.os_time(:microsecond)

    assert Otlp.post("/metrics", token, body, seq).status == 200
    assert gzip_post(token, :zlib.gzip(JSON.encode!(body)), seq + 1).status == 200

    assert [plain, gzip] =
             Batch
             |> Ash.read!(authorize?: false)
             |> Enum.filter(&(&1.source_id == source.id))
             |> Enum.sort_by(& &1.seq)

    assert plain.payload["records"] == gzip.payload["records"]
  end

  @tag scenario: "observability/FR-030/S2"
  @tag config: [lagrange_observability: [ingest_limit: 1_048_576]]
  test "a body that inflates past the limit is refused", %{source: source, token: token} do
    padding = :binary.copy("a", 50 * 1_048_576)
    compressed = :zlib.gzip(~s({"resourceMetrics":[],"padding":") <> padding <> ~s("}))
    assert byte_size(compressed) < 1_048_576

    conn = gzip_post(token, compressed, System.os_time(:microsecond))

    assert conn.status == 413
    assert JSON.decode!(conn.resp_body)["error"] =~ "1048576"

    assert [] ==
             Batch
             |> Ash.read!(authorize?: false)
             |> Enum.filter(&(&1.source_id == source.id))
  end

  defp gzip_post(token, compressed, seq) do
    Plug.Test.conn(:post, "/metrics", compressed)
    |> put_req_header("content-type", "application/json")
    |> put_req_header("content-encoding", "gzip")
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("x-lagrange-sequence", to_string(seq))
    |> Lagrange.Observability.Ingest.call([])
  end
end
