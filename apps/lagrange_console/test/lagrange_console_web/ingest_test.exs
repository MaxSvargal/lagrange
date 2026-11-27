# protects: monitoring-console/FR-032 the ingest keeps its machine key
defmodule LagrangeConsoleWeb.IngestTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  @body ~s({"resourceMetrics":[]})

  defp post_batch(conn, authorization) do
    conn
    |> put_req_header("content-type", "application/json")
    |> then(&if(authorization, do: put_req_header(&1, "authorization", authorization), else: &1))
    |> post("/observe/v1/metrics", @body)
  end

  defp batches, do: Ash.count!(Lagrange.Observability.Batch, authorize?: false)

  @tag scenario: "monitoring-console/FR-032/S3"
  test "a post without its source token is refused", %{conn: conn} do
    source =
      Lagrange.Observability.enroll_source!(
        "console-#{System.unique_integer([:positive])}",
        :server,
        "ops",
        authorize?: false
      )

    before = batches()

    assert post_batch(conn, nil).status == 401
    assert post_batch(build_conn(), "Bearer not-a-token").status == 401
    assert batches() == before

    assert post_batch(build_conn(), "Bearer " <> source.__metadata__.token).status == 200
  end
end
