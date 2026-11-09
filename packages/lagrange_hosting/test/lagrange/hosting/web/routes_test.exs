defmodule Lagrange.Hosting.Web.RoutesTest do
  @moduledoc "Hosting's public routes mount with the rest (`web-shell/FR-431`)."
  use Lagrange.Platform.DataCase, async: true

  import Plug.Test, only: [conn: 3]

  @endpoint Lagrange.Hosting.Test.Endpoint

  defp request(method, path, body, token) do
    method
    |> conn(path, Jason.encode!(body))
    |> Plug.Conn.put_req_header("content-type", "application/json")
    |> Plug.Conn.put_req_header("authorization", "Bearer " <> token)
    |> @endpoint.call(@endpoint.init([]))
  end

  @tag scenario: "web-shell/FR-431/S2"
  @tag subject: "web-shell/FR-431/S2/the-gateway-answers-under-gateway-v1"
  test "the AI gateway answers under /gateway/v1" do
    conn = request(:post, "/gateway/v1/chat", %{"messages" => []}, "forged.mac")

    assert conn.status == 401
    assert Jason.decode!(conn.resp_body) == %{"error" => "unknown_token"}

    conn = request(:post, "/gateway/v1/embeddings", %{}, "forged.mac")
    assert Jason.decode!(conn.resp_body) == %{"error" => "input_required"}
  end

  @tag scenario: "web-shell/FR-431/S2"
  @tag subject: "web-shell/FR-431/S2/the-web-kit-s-api-answers-under-api-v1"
  test "the web kit's API answers under /api/v1" do
    conn = request(:get, "/api/v1/runs/#{Ash.UUID.generate()}/events", %{}, "forged")

    assert conn.status == 401
    assert [~s(Bearer realm=) <> _] = Plug.Conn.get_resp_header(conn, "www-authenticate")
  end
end
