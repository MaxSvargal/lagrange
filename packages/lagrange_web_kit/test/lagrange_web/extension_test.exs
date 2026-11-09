defmodule LagrangeWeb.ExtensionTest do
  @moduledoc "The web kit starts its own processes (`web-shell/FR-431`)."
  use ExUnit.Case, async: true

  @tag scenario: "web-shell/FR-431/S1"
  @tag subject: "web-shell/FR-431/S1/the-kit-s-processes-run-in-a-product"
  test "the kit's processes run in a product that starts none of them" do
    assert :ets.whereis(LagrangeWeb.Auth.Throttle.Counter) != :undefined
    assert :ets.whereis(LagrangeWeb.Api.RateLimit.Counter) != :undefined
    assert Process.whereis(LagrangeWeb.IdentityAnnouncement.Registry)
  end

  @tag scenario: "web-shell/FR-431/S1"
  @tag subject: "web-shell/FR-431/S1/a-product-that-registers-no-kit-gets"
  test "a product that registers no kit gets none of its children" do
    children =
      Lagrange.Platform.Application.extensions(LagrangeWeb.Test.RoutedProduct)
      |> Enum.flat_map(fn {extension, options} ->
        Lagrange.Extension.get(extension, :children, [options])
      end)

    refute LagrangeWeb.IdentityAnnouncement in children
  end
end
