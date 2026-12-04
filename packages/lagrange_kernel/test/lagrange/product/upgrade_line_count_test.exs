defmodule Lagrange.Product.UpgradeLineCountTest do
  @moduledoc "`platform/FR-212`: an upgrade notice says how many calls its line holds."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # protects: platform/FR-212 -- a line with two retargeted calls gets one notice that says 2 calls

  import Igniter.Test, only: [test_project: 1]

  alias Mix.Tasks.LagrangeKernel.Upgrade, as: KernelUpgrade

  @twice """
  defmodule Test.Twice do
    alias Lagrange.Engine

    def both(a, b), do: {Engine.signal(a, :go, %{}, []), Engine.signal(b, :go, %{}, [])}

    def one(a), do: Engine.signal(a, :stop, %{}, [])
  end
  """

  defp upgrade(files) do
    step = for {"2917ace1", _, _} = step <- KernelUpgrade.steps(nil, "old", "new"), do: step

    [files: files]
    |> test_project()
    |> Lagrange.Product.Upgrade.run("old", "new", step)
  end

  @tag scenario: "platform/FR-212/S1"
  test "two calls on one line get one notice that counts them" do
    igniter = upgrade(%{"lib/test/twice.ex" => @twice})

    notices =
      igniter.notices |> Enum.reverse() |> Enum.filter(&(&1 =~ "lib/test/twice.ex:"))

    assert [two, one] = notices
    assert two =~ "lib/test/twice.ex:4 "
    assert two =~ "(2 calls on this line)"
    assert one =~ "lib/test/twice.ex:6 "
    refute one =~ "calls on this line"
  end
end
