defmodule Gatehouse.ShippedFixesTest do
  @moduledoc """
  `verification/FR-1245`: `mix fix` of a product runs the tasks its
  dependencies ship as fixes.
  """
  # protects: verification/FR-1245
  use ExUnit.Case, async: true

  alias Gatehouse.Gates

  @tag subject: "verification/FR-1245/a-products-fix-runs-the-shipped-tasks"
  test "the product preset collects each dependency's fixes, another project none" do
    app = :"fixes_fixture_#{System.unique_integer([:positive])}"

    :ok =
      :application.load(
        {:application, app,
         [
           description: ~c"fixture",
           vsn: ~c"0.0.0",
           modules: [],
           registered: [],
           applications: [:kernel],
           env: [gatehouse_fixes: ["lagrange.golden.write"]]
         ]}
      )

    on_exit(fn -> :application.unload(app) end)

    product = [gates: [preset: :product]]
    assert Gates.shipped_fixes(product, [app, :kernel]) == ["lagrange.golden.write"]
    assert Gates.shipped_fixes([gates: [steps: []]], [app]) == []
    assert Gates.shipped_fixes([gates: Ops.Gates], [app]) == []
  end
end
