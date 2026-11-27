defmodule Gatehouse.SourceRules.TestIntegrityMergeTest do
  @moduledoc "A merge is measured by what it changes, not by the tests it takes from the other side."
  # guards: Gatehouse.SourceRules.TestIntegrity
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file "test/shop_test.exs"

  @tests """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
      refute Shop.total([1]) == 0
    end
  end
  """

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[]\n",
      "lib/shop.ex" => "defmodule Shop do\n  def total(xs), do: Enum.sum(xs)\nend\n",
      "lib/cart.ex" => "defmodule Cart do\nend\n",
      @test_file => @tests
    })

    git!(dir, ["checkout", "-q", "-b", "side"])
    put!(dir, @test_file, String.replace(@tests, "    assert Shop.total([]) == 0\n", ""))
    put!(dir, "lib/shop.ex", "defmodule Shop do\n  def total(xs), do: Enum.sum(xs) + 0\nend\n")
    commit!(dir, "Side rewrites the shop test")

    git!(dir, ["checkout", "-q", "main"])
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "lib/cart.ex", "defmodule Cart do\n  def count(xs), do: length(xs)\nend\n")
    commit!(dir, "Work adds a count")
    git!(dir, ["branch", "start"])
    git!(dir, ["merge", "--no-commit", "--no-ff", "-q", "side"])
    :ok
  end

  test "a test file taken as the other side left it does not block the merge", %{tmp_dir: dir} do
    assert TestIntegrity.run(dir, actor: :agent, base: "start") == :ok
  end

  test "a test file the merge itself weakens still blocks", %{tmp_dir: dir} do
    put!(
      dir,
      @test_file,
      @tests
      |> String.replace("    assert Shop.total([]) == 0\n", "")
      |> String.replace("    refute Shop.total([1]) == 0\n", "")
    )

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, base: "start")
    assert text =~ @test_file
  end
end
