defmodule LagrangeAdminWeb.ErrorJSONTest do
  use ExUnit.Case, async: true

  # guards: admin-console/FR-013

  @tag subject: "LagrangeAdminWeb.ErrorJSON/renders-404"
  test "renders 404" do
    assert LagrangeAdminWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  @tag subject: "LagrangeAdminWeb.ErrorJSON/renders-500"
  test "renders 500" do
    assert LagrangeAdminWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
