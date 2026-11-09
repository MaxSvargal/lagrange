defmodule MyAppWeb.PagesTest do
  use MyAppWeb.ConnCase, async: true

  import PhoenixTest

  @paths MY_APP_PATHS

  test "a signed-out visitor lands where each page of the design is expected", %{conn: conn} do
    for {path, expected} <- @paths do
      conn
      |> visit(path)
      |> assert_path(expected)
    end
  end
end
