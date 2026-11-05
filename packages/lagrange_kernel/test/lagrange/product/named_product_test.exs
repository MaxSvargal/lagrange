defmodule Lagrange.Platform.Test.NamedProductTest do
  @moduledoc """
  `Lagrange.Platform.Test.NamedProduct.named/1` defines a product module once,
  whichever async tests ask for the same name at the same time.
  """
  # guards: two tests naming the same product at once both define its module,
  # and the second fails with "currently being defined" (slug_test, passkey_test)
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Test.NamedProduct

  @tag subject: "Lagrange.Platform.Test.NamedProduct/one-definition-per-name"
  test "concurrent callers with one new name all get the one module" do
    name = "Concurrent #{System.unique_integer([:positive])}"

    modules =
      1..16
      |> Enum.map(fn _ -> Task.async(fn -> NamedProduct.named(name) end) end)
      |> Task.await_many(60_000)

    assert [module] = Enum.uniq(modules)
    assert Code.ensure_loaded?(module)
  end
end
