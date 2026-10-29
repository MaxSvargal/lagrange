defmodule LagrangeAdminWeb.ErrorHTMLTest do
  use ExUnit.Case, async: true

  # guards: admin-console/FR-013

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  @tag subject: "LagrangeAdminWeb.ErrorHTML/renders-404-html"
  test "renders 404.html" do
    assert render_to_string(LagrangeAdminWeb.ErrorHTML, "404", "html", []) == "Not Found"
  end

  @tag subject: "LagrangeAdminWeb.ErrorHTML/renders-500-html"
  test "renders 500.html" do
    assert render_to_string(LagrangeAdminWeb.ErrorHTML, "500", "html", []) ==
             "Internal Server Error"
  end
end
