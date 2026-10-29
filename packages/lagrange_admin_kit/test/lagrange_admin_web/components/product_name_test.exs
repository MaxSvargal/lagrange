defmodule LagrangeAdminWeb.ProductNameTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  @tag scenario: "platform/FR-069/S1"
  test "the studio's page title and the admin root carry the declared identity name" do
    assert names() == %{studio: "Fixture", admin: "Fixture admin", app: "Fixture"}
  end

  @tag scenario: "platform/FR-069/S2"
  test "a configured product name wins in the page titles and the admin root" do
    platform = Lagrange.Config.get_env(:lagrange_platform, Lagrange.Platform, [])

    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Platform => Keyword.put(platform, :product_name, "Axonn")
    })

    assert names() == %{studio: "Axonn", admin: "Axonn admin", app: "Axonn"}
  end

  defp names do
    assigns = %{inner_content: "", conn: nil}

    studio =
      assigns |> LagrangeWeb.Layouts.root() |> rendered_to_string() |> LazyHTML.from_document()

    admin =
      assigns
      |> LagrangeAdminWeb.Layouts.root()
      |> rendered_to_string()
      |> LazyHTML.from_document()

    %{
      studio: studio |> LazyHTML.query("title") |> LazyHTML.text() |> String.trim(),
      admin:
        admin
        |> LazyHTML.query("title")
        |> LazyHTML.text()
        |> String.split(~r/\s+/, parts: 3)
        |> Enum.take(2)
        |> Enum.join(" "),
      app: admin |> LazyHTML.query("html") |> LazyHTML.attribute("data-app") |> List.first()
    }
  end
end
