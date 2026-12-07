defmodule Gatehouse.ComplexityDeclarationsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Complexity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp settings(dir, declarations),
    do: put(dir, ".gatehouse.exs", inspect(complexity: [declarations: declarations]))

  defp resource(name),
    do: "defmodule #{name} do\n  use Ash.Resource, domain: Shop\n\n  attributes do\n  end\nend\n"

  defp plain(name, lines) do
    body = Enum.map_join(1..lines, "\n", &"  def f#{&1}, do: #{&1}")
    "defmodule #{name} do\n#{body}\nend\n"
  end

  defp measures(dir) do
    [{"packages/p", measures}] = Complexity.measure(dir)
    measures
  end

  defp ceiling(dir), do: File.read!(Path.join(dir, "packages/p/complexity.ceiling"))

  defp declarations(dir) do
    {_ratio, names} = measures(dir)["lines_per_declaration"]

    Enum.find_value(names, fn
      "declarations " <> n -> String.to_integer(n)
      _ -> nil
    end)
  end

  @tag scenario: "testing/FR-1015/S1"
  test "lib lines that grow faster than declarations are reported with both values", %{
    tmp_dir: dir
  } do
    settings(dir, [Ash.Resource])
    put(dir, "packages/p/lib/order.ex", resource("Shop.Order"))
    put(dir, "packages/p/lib/item.ex", resource("Shop.Item"))
    put(dir, "packages/p/test/order_test.exs", plain("Shop.OrderTest", 20))
    Complexity.write(dir)

    assert ceiling(dir) =~ "lines_per_declaration 5\n"
    assert ceiling(dir) =~ "test_lines_per_declaration 11\n"
    assert Complexity.findings(dir) == []

    for i <- 1..5, do: put(dir, "packages/p/lib/helpers_#{i}.ex", plain("Shop.Helpers#{i}", 100))

    assert [finding] = Complexity.findings(dir)
    refute Gatehouse.Check.blocking?(Complexity)
    assert finding.file == "packages/p/complexity.ceiling"
    assert finding.message =~ "lines_per_declaration 260 > 5"
    assert finding.message =~ "lines 520"
    assert finding.message =~ "declarations 2"
  end

  @tag scenario: "testing/FR-1015/S2"
  test "writing lowers a row and never raises one", %{tmp_dir: dir} do
    settings(dir, [Ash.Resource])
    put(dir, "packages/p/lib/order.ex", resource("Shop.Order"))
    put(dir, "packages/p/test/order_test.exs", plain("Shop.OrderTest", 40))

    put(
      dir,
      "packages/p/complexity.ceiling",
      "test_lines_per_declaration 3\nlines_per_declaration 90\n"
    )

    Complexity.write(dir)

    assert ceiling(dir) =~ "test_lines_per_declaration 3\n"
    assert ceiling(dir) =~ "lines_per_declaration 5\n"
    assert [%{message: "test_lines_per_declaration 42 > 3" <> _}] = Complexity.findings(dir)
  end

  @tag scenario: "testing/FR-1016/S1"
  test "a test support resource does not count", %{tmp_dir: dir} do
    settings(dir, [Ash.Resource])
    put(dir, "packages/p/lib/order.ex", resource("Shop.Order"))
    assert declarations(dir) == 1

    put(dir, "packages/p/test/support/fake.ex", resource("Shop.Fake"))
    assert declarations(dir) == 1
  end

  @tag scenario: "testing/FR-1016/S2"
  test "with no declaration neither row is written nor reported", %{tmp_dir: dir} do
    settings(dir, [Ash.Resource])
    put(dir, "packages/p/lib/helpers.ex", plain("Shop.Helpers", 10))
    Complexity.write(dir)

    refute ceiling(dir) =~ "per_declaration"
    refute Map.has_key?(measures(dir), "lines_per_declaration")

    put(dir, "packages/p/complexity.ceiling", ceiling(dir) <> "lines_per_declaration 4\n")
    Complexity.write(dir)

    assert ceiling(dir) =~ "lines_per_declaration 4\n"
    assert Complexity.findings(dir) == []
  end

  @tag scenario: "testing/FR-1016/S2"
  test "with no declarations setting neither row is measured", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/order.ex", resource("Shop.Order"))

    refute Map.has_key?(measures(dir), "lines_per_declaration")
    refute Map.has_key?(measures(dir), "test_lines_per_declaration")
  end

  @tag subject: "testing/FR-1016"
  test "a module using a module under a declared one does not count", %{tmp_dir: dir} do
    settings(dir, [Ash.Resource])
    put(dir, "packages/p/lib/order.ex", resource("Shop.Order"))

    put(dir, "packages/p/lib/change.ex", """
    defmodule Shop.Changes.Stamp do
      use Ash.Resource.Change
    end
    """)

    assert declarations(dir) == 1
  end

  @tag subject: "testing/FR-1016"
  test "a wrapper whose use sits inside quote does not count, its users do", %{tmp_dir: dir} do
    settings(dir, [Shop.Resource, Ash.Resource])

    put(dir, "packages/p/lib/resource.ex", """
    defmodule Shop.Resource do
      defmacro __using__(opts) do
        quote do
          use Ash.Resource, unquote(opts)
        end
      end
    end
    """)

    put(dir, "packages/p/lib/order.ex", """
    defmodule Shop.Order do
      alias Shop.Resource, as: R
      use R, domain: Shop
    end
    """)

    assert declarations(dir) == 1
  end

  @tag subject: "testing/FR-1016"
  test "a module with two matching use lines counts once", %{tmp_dir: dir} do
    settings(dir, [Shop.Resource, Ash.Resource])

    put(dir, "packages/p/lib/order.ex", """
    defmodule Shop.Order do
      use Shop.Resource
      use Ash.Resource, domain: Shop
    end
    """)

    assert declarations(dir) == 1
  end
end
