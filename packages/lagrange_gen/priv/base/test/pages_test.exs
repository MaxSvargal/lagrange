defmodule MyAppWeb.PagesTest do
  use MyAppWeb.ConnCase, async: true

  import PhoenixTest

  @paths MY_APP_PATHS

  test "every page of the design is served at its own address", %{conn: conn} do
    for path <- @paths do
      conn
      |> visit(path)
      |> assert_path(path)
    end
  end
end
