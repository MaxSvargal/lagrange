defmodule LagrangeAdminWeb.ExtensionTest do
  @moduledoc "The admin kit starts its own processes (`web-shell/FR-431`)."
  use ExUnit.Case, async: true

  @tag scenario: "web-shell/FR-431/S1"
  @tag subject: "web-shell/FR-431/S1/the-atlas-feed-runs-in-a-product-that"
  test "the atlas feed runs in a product that starts none of the kit's children" do
    assert Process.whereis(LagrangeAdminWeb.AtlasLive.Feed)
  end
end
