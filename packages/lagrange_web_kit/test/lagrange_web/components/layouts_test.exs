defmodule LagrangeWeb.LayoutsTest.Extras do
  @moduledoc false
  use Phoenix.Component

  def counter(assigns), do: ~H|<div data-part="product-extras"></div>|
end

defmodule LagrangeWeb.LayoutsTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config
  import Phoenix.LiveViewTest

  alias LagrangeWeb.LayoutsTest.Extras

  defp body do
    (&LagrangeWeb.Layouts.root/1)
    |> render_component(inner_content: Phoenix.HTML.raw(~s|<main data-part="page"></main>|))
    |> LazyHTML.from_document()
    |> LazyHTML.query("body > *")
    |> Enum.map(&(&1 |> LazyHTML.attribute("data-part") |> List.first()))
  end

  @tag subject: "LagrangeWeb.Layouts/root-extras-render-first"
  test "the configured root_extras component renders first in the body" do
    with_config(:lagrange_kernel, %{Lagrange.Platform => [root_extras: {Extras, :counter}]})

    assert body() == ["product-extras", "page"]
  end

  @tag subject: "LagrangeWeb.Layouts/no-root-extras-only-page"
  test "with no root_extras the body holds only the page" do
    with_config(:lagrange_kernel, %{Lagrange.Platform => []})

    assert body() == ["page"]
  end
end
