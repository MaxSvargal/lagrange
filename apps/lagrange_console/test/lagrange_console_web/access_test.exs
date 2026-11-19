# protects: monitoring-console/FR-007 only an operator signs in, and the console adds no machine
defmodule LagrangeConsoleWeb.AccessTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  setup do
    name = "mac-#{System.unique_integer([:positive])}"
    Lagrange.Observability.enroll_source!(name, :workstation, "ops", authorize?: false)
    %{name: name}
  end

  @tag scenario: "monitoring-console/FR-007/S1"
  test "a person who is not an operator is refused", %{conn: conn, name: name} do
    refused = conn |> user_conn() |> get(~p"/machines")

    assert refused.status == 403
    refute refused.resp_body =~ name
  end

  test "an operator sees the enrolled machines", %{conn: conn, name: name} do
    assert html = conn |> operator_conn() |> get(~p"/machines") |> html_response(200)
    assert html =~ name
  end

  test "no one signed in is sent to sign-in", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/machines")) == "/sign-in"
  end
end
