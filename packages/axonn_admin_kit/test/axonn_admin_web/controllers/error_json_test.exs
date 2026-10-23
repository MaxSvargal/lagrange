defmodule AxonnAdminWeb.ErrorJSONTest do
  use ExUnit.Case, async: true

  # guards: admin-console/FR-013

  @tag subject: "AxonnAdminWeb.ErrorJSON/renders-404"
  test "renders 404" do
    assert AxonnAdminWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  @tag subject: "AxonnAdminWeb.ErrorJSON/renders-500"
  test "renders 500" do
    assert AxonnAdminWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
