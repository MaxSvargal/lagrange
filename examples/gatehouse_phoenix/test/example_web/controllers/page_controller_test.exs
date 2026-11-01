defmodule ExampleWeb.PageControllerTest do
  use ExampleWeb.ConnCase

  @tag scenario: "home/FR-001/S1"
  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Peace of mind from prototype to production"
  end
end
