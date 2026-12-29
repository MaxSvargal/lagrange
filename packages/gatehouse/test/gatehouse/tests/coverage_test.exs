# protects: testing/FR-1381
defmodule Gatehouse.Tests.CoverageTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Coverage

  @a "test/shop/a_test.exs"
  @b "test/shop/b_test.exs"
  @ref "refs/gatehouse/coverage"

  defp run(events, opts \\ []) do
    state = Coverage.new(Keyword.merge([app: "", reading: %{}], opts))

    events
    |> Enum.reduce(state, fn {event, reading}, state -> Coverage.step(state, event, reading) end)
    |> Coverage.part()
  end

  @tag scenario: "testing/FR-1381/S1"
  test "a module counts for the test module that ran it" do
    part =
      run([
        {{:module_started, ATest, @a}, %{}},
        {{:module_finished, ATest, @a}, %{"Shop.X" => 3}},
        {{:module_started, BTest, @b}, %{"Shop.X" => 3}},
        {{:module_finished, BTest, @b}, %{"Shop.X" => 3, "Shop.Y" => 1}},
        {:suite_finished, %{"Shop.X" => 3, "Shop.Y" => 1}}
      ])

    assert part.tests == %{@a => ["Shop.X"], @b => ["Shop.Y"]}
    assert part.load == []
  end

  @tag scenario: "testing/FR-1381/S2"
  test "concurrent test modules share what ran" do
    part =
      run([
        {{:module_started, ATest, @a}, %{}},
        {{:module_started, BTest, @b}, %{}},
        {{:module_finished, BTest, @b}, %{"Shop.X" => 2}},
        {{:module_finished, ATest, @a}, %{"Shop.X" => 2}},
        {:suite_finished, %{"Shop.X" => 2}}
      ])

    assert part.tests == %{@a => ["Shop.X"], @b => ["Shop.X"]}
  end

  @tag scenario: "testing/FR-1381/S3"
  test "code run outside every test module counts for the app" do
    part =
      run(
        [
          {{:module_started, ATest, @a}, %{"Shop.H" => 1}},
          {{:module_finished, ATest, @a}, %{"Shop.H" => 1, "Shop.X" => 1}},
          {:suite_finished, %{"Shop.H" => 2, "Shop.X" => 1}}
        ],
        app: "packages/shop",
        loaded: ["Shop.Application"]
      )

    assert part.app == "packages/shop"
    assert part.tests == %{@a => ["Shop.X"]}
    assert part.load == ["Shop.Application", "Shop.H"]
  end

  test "parts of one file from two VMs merge" do
    one = %{app: "", tests: %{@a => ["Shop.X"]}, load: ["Shop.H"]}
    two = %{app: "", tests: %{@a => ["Shop.Y"], @b => ["Shop.Y"]}, load: ["Shop.G"]}

    assert Coverage.merge([one, two]) == %{
             tests: %{@a => ["Shop.X", "Shop.Y"], @b => ["Shop.Y"]},
             load: %{"" => ["Shop.G", "Shop.H"]}
           }
  end

  describe "the map ref" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @tag scenario: "testing/FR-1381/S4"
    test "the ref holds one map, keyed by its commit", %{tmp_dir: dir} do
      GitFixture.repo!(dir, %{"lib/a.ex" => "defmodule A, do: nil\n"})
      c1 = head(dir)
      GitFixture.put!(dir, "lib/a.ex", "defmodule A, do: :changed\n")
      c2 = head(GitFixture.commit!(dir, "second"))

      Coverage.publish(dir, c1, %{tests: %{@a => ["A"]}, load: %{}})
      Coverage.publish(dir, c2, %{tests: %{@b => ["A"]}, load: %{}})

      assert {:ok, map} = Coverage.read(dir)
      assert map.commit == c2
      assert map.tests == %{@b => ["A"]}

      message = GitFixture.git!(dir, ["log", "-1", "--format=%B", @ref])
      assert message =~ "coverage of #{c2}"
      assert message =~ "Coverage-Version: 1"

      assert GitFixture.git!(dir, ["log", "--format=%H", @ref])
             |> String.split()
             |> length() == 1
    end

    test "a missing ref or another version is an error", %{tmp_dir: dir} do
      GitFixture.repo!(dir, %{"lib/a.ex" => "defmodule A, do: nil\n"})
      assert {:error, "no map at " <> _} = Coverage.read(dir)

      Coverage.publish(dir, head(dir), %{tests: %{}, load: %{}})
      {:ok, map} = Coverage.read(dir)
      put_raw(dir, %{map | version: 999})

      assert {:error, "map version " <> _} = Coverage.read(dir)
    end
  end

  defp head(dir), do: dir |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  defp put_raw(dir, map) do
    path = Path.join(dir, "raw.etf")
    File.write!(path, :erlang.term_to_binary(map))
    blob = dir |> GitFixture.git!(["hash-object", "-w", path]) |> String.trim()
    File.rm!(path)
    GitFixture.git!(dir, ["update-ref", @ref, raw_commit(dir, blob)])
  end

  defp raw_commit(dir, blob) do
    index = Path.join(dir, ".git/raw-index")
    env = [{"GIT_INDEX_FILE", index}]

    {_, 0} =
      System.cmd("git", ["update-index", "--add", "--cacheinfo", "100644,#{blob},map.etf"],
        cd: dir,
        env: env
      )

    {tree, 0} = System.cmd("git", ["write-tree"], cd: dir, env: env)

    dir
    |> GitFixture.git!([
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "commit-tree",
      String.trim(tree),
      "-m",
      "raw"
    ])
    |> String.trim()
  end
end
