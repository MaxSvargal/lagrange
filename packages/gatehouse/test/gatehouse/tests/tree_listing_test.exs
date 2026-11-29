defmodule Gatehouse.Tests.TreeListingTest do
  @moduledoc """
  `testing/FR-1624` -- a test that lists the project tree is selected, and its
  key moves, when a source or test file is added, removed or renamed.
  """
  # protects: testing/FR-1624
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @walker "test/fx/walk_test.exs"
  @plain "test/fx/a_test.exs"

  @settings """
  [
    tests: [
      sources: ["lib/**/*.ex"],
      tests: ["test/**/*_test.exs"],
      globals: ["mix.lock"],
      store: "fx-test-passes"
    ]
  ]
  """

  @walks """
  defmodule Fx.WalkTest do
    use ExUnit.Case

    test "every test file is async" do
      for file <- Path.wildcard(Path.join(__DIR__, "**/*_test.exs")),
          do: assert(File.read!(file) =~ "async: true")
    end
  end
  """

  defp plain(name),
    do: "defmodule Fx.#{name}Test do\n  use ExUnit.Case\n  test \"a\", do: Fx.A.f()\nend\n"

  defp project!(root) do
    GitFixture.repo!(root, %{
      ".gatehouse.exs" => @settings,
      "mix.lock" => "%{}\n",
      "lib/fx/a.ex" => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
      @plain => plain("A"),
      @walker => @walks
    })
  end

  defp graph(root, mode), do: Closure.build(root, mode: mode, ports: %{})

  defp selected(root, mode), do: root |> graph(mode) |> Affected.since("HEAD") |> Map.new()

  @tag scenario: "testing/FR-1624/S1"
  test "an added test file selects the tree walker in both modes", %{tmp_dir: root} do
    project!(root)
    GitFixture.put!(root, "test/fx/b_test.exs", plain("B"))

    for mode <- [:module, :node] do
      picked = selected(root, mode)
      assert picked[@walker] == "added or removed: test/fx/b_test.exs", inspect(mode)
      refute Map.has_key?(picked, @plain), inspect(mode)
    end
  end

  @tag scenario: "testing/FR-1624/S2"
  test "a removed or renamed test file selects it, an edited one does not", %{tmp_dir: root} do
    project!(root)
    GitFixture.git!(root, ["mv", @plain, "test/fx/c_test.exs"])

    for mode <- [:module, :node] do
      assert selected(root, mode)[@walker] =~ "added or removed: test/fx/", inspect(mode)
    end

    GitFixture.git!(root, ["mv", "test/fx/c_test.exs", @plain])
    GitFixture.put!(root, @plain, plain("A") <> "# edited\n")

    for mode <- [:module, :node] do
      refute Map.has_key?(selected(root, mode), @walker), inspect(mode)
    end
  end

  @tag scenario: "testing/FR-1624/S3"
  test "an added test file moves the walker's key, an edited one does not", %{tmp_dir: root} do
    project!(root)
    store = Path.join(root, ".store/fx-test-passes")

    for mode <- [:module, :node] do
      key = Map.fetch!(Closure.keys_in(graph(root, mode), [@walker]), @walker)
      :ok = Store.record(store, key)
    end

    GitFixture.put!(root, @plain, plain("A") <> "# edited\n")

    for mode <- [:module, :node] do
      refute @walker in Closure.unpassed_in(graph(root, mode), store), inspect(mode)
    end

    GitFixture.put!(root, "test/fx/b_test.exs", plain("B"))

    for mode <- [:module, :node] do
      assert @walker in Closure.unpassed_in(graph(root, mode), store), inspect(mode)
    end
  end
end
