# protects: monitoring-console/FR-032 the console asks no one to sign in, and the host's basic auth stands in front
defmodule LagrangeConsoleWeb.AccessTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  setup do
    name = "mac-#{System.unique_integer([:positive])}"
    Lagrange.Observability.enroll_source!(name, :workstation, "ops", authorize?: false)
    %{name: name}
  end

  @tag scenario: "monitoring-console/FR-032/S1"
  test "every page renders without a session", %{conn: conn, name: name} do
    pages =
      ~w(/ /machines /waiting /changes /gates /spend /delivery /metrics) ++ ["/machines/#{name}"]

    for path <- pages do
      assert get(conn, path).status == 200, "#{path} did not answer 200"
    end

    assert conn |> get(~p"/machines") |> html_response(200) =~ name
  end

  @tag scenario: "monitoring-console/FR-032/S2"
  test "no route answers a sign-in", %{conn: conn} do
    for {method, path} <- [
          {:get, "/sign-in"},
          {:post, "/sign-in"},
          {:delete, "/sign-out"},
          {:get, "/enroll?token=x"}
        ] do
      response = dispatch(conn, @endpoint, method, path, %{})

      assert response.status == 404, "#{method} #{path} answered #{response.status}"
      session = response.private[:plug_session] || %{}
      assert session |> Map.keys() |> Enum.reject(&(&1 == "_csrf_token")) == []
    end
  end
end
