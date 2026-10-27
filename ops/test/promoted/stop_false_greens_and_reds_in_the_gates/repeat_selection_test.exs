defmodule Axonn.Promoted.StopFalseGreensAndRedsInTheGates.RepeatSelectionTest do
  @moduledoc """
  Promoted out of the archived change stop-false-greens-and-reds-in-the-gates.

  `testing/FR-079/S1` -- a test file the branch did not touch is not repeated.
  `testing/FR-079/S2` -- a failing repeat check does not skip the suites.
  """
  use ExUnit.Case, async: true

  alias Ops.Gates
  alias Ops.Gates.Runs

  @compile {:no_warn_undefined, [{Ops.Gates.Runs, :repeat_selection, 2}]}

  @tag scenario: "testing/FR-079/S1"
  @tag :tmp_dir
  test "testing/FR-079/S1: only the changed product test file is selected", %{tmp_dir: root} do
    files = %{
      "apps/axonn/lib/axonn/widget.ex" => "defmodule Axonn.Widget do\n  def x, do: 1\nend\n",
      "apps/axonn/test/axonn/widget_test.exs" =>
        "defmodule Axonn.WidgetTest do\n  use ExUnit.Case\n  test \"x\", do: assert(Axonn.Widget.x() == 1)\nend\n",
      "apps/axonn/test/axonn/other_test.exs" =>
        "defmodule Axonn.OtherTest do\n  use ExUnit.Case\n  test \"y\", do: assert(Axonn.Widget.x() == 1)\nend\n",
      "apps/axonn/test/promoted/a_change/support/fixture_package/test/order_test.exs" =>
        "defmodule FixturePackage.OrderTest do\n  use ExUnit.Case\nend\n",
      "packages/lagrange_engine/test/engine_test.exs" =>
        "defmodule EngineTest do\n  use ExUnit.Case\nend\n"
    }

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), text)
    end

    changed = [
      "apps/axonn/lib/axonn/widget.ex",
      "apps/axonn/test/axonn/widget_test.exs",
      "apps/axonn/test/axonn/gone_test.exs",
      "apps/axonn/test/support/helpers.ex",
      "apps/axonn/test/promoted/a_change/support/fixture_package/test/order_test.exs",
      "packages/lagrange_engine/test/engine_test.exs"
    ]

    assert Runs.repeat_selection(changed, root) == ["apps/axonn/test/axonn/widget_test.exs"]
  end

  @tag scenario: "testing/FR-079/S2"
  test "testing/FR-079/S2: a failing repeat step leaves every suite to report its own result" do
    steps =
      for step <- Gates.list(:prepush) do
        run =
          if step.name in ["package_repeat", "product_repeat"],
            do: fn _ -> {:error, "#{step.name} flaked"} end,
            else: fn _ -> :ok end

        %{step | run: run}
      end

    names = Enum.map(steps, & &1.name)
    suites = ["test_system", "affected_platform", "affected_product"]

    assert Enum.find_index(names, &(&1 == "product_repeat")) >
             Enum.max(Enum.map(suites, fn suite -> Enum.find_index(names, &(&1 == suite)) end))

    statuses = steps |> Gatehouse.Gates.run() |> Map.new(&{&1.step.name, &1.status})

    assert Map.take(statuses, suites) == Map.new(suites, &{&1, :ok})
    assert statuses["product_repeat"] == :failed
  end
end
