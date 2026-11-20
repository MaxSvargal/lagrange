defmodule LagrangeConsoleWeb.IngestTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  @body ~s({"resourceMetrics":[]})

  test "the console takes an agent's batch at /observe/v1 under its source token", %{conn: conn} do
    source =
      Lagrange.Observability.enroll_source!(
        "console-#{System.unique_integer([:positive])}",
        :server,
        "ops",
        authorize?: false
      )

    ingest = fn conn, token ->
      conn
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer " <> token)
      |> post("/observe/v1/metrics", @body)
    end

    assert ingest.(conn, source.__metadata__.token).status == 200
    assert ingest.(build_conn(), "not-a-token").status == 401
  end
end
