defmodule Gatehouse.Tests.OnlyTagsTest do
  @moduledoc """
  A lane filtered by `--only TAG` is cut into items of the selected files
  that can hold a TAG test, and an item its filter leaves with no test passes
  with zero tests (`testing/FR-1380`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1380: a tag-filtered lane's items hold files with a tagged test,
  # and an item whose filter selects no test is green, so a lane is never red with every test passing

  alias Gatehouse.Tests.{Lanes, OnlyTags, Store}

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"test", "", [], []}, {"storage", "", ["--only", "storage"], []}]

    @impl true
    def split("test"), do: :partitioned
    def split(_name), do: :single

    @impl true
    def cases, do: 2
  end

  @untagged ~w(test/a_test.exs test/b_test.exs test/c_test.exs test/d_test.exs test/e_test.exs)

  # A git project whose one tagged file tags a test itself, one whose case
  # template tags it, and five files with no tagged test, each recorded at 60 s.
  defp project!(root) do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      "[tests: [store: \"only-tags-test-passes\"]]\n"
    )

    File.mkdir_p!(Path.join(root, "test/support"))

    File.write!(Path.join(root, "test/support/storage_case.ex"), """
    defmodule StorageCase do
      defmacro __using__(_opts) do
        quote do
          use ExUnit.Case
          @moduletag storage: true
        end
      end
    end
    """)

    File.write!(Path.join(root, "test/tagged_test.exs"), """
    defmodule TaggedTest do
      use ExUnit.Case
      @tag :storage
      test "puts", do: assert(true)
    end
    """)

    File.write!(Path.join(root, "test/template_test.exs"), """
    defmodule TemplateTest do
      use StorageCase
      test "gets", do: assert(true)
    end
    """)

    for file <- @untagged do
      name = file |> Path.basename(".exs") |> Macro.camelize()
      File.write!(Path.join(root, file), "defmodule #{name} do\n  use ExUnit.Case\nend\n")
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    store = Store.default(root)
    tests = ["test/tagged_test.exs", "test/template_test.exs" | @untagged]
    for test <- tests, do: Store.record_duration(store, test, :plain, 60_000)
    tests
  end

  defp files({_name, _dir, args, _env}), do: Enum.filter(args, &String.ends_with?(&1, ".exs"))

  @tag scenario: "testing/FR-1380/S1"
  test "a tag-filtered lane's items hold only files that can hold a tagged test", %{tmp_dir: root} do
    tests = project!(root)
    selection = %{tests: tests, machine_global: MapSet.new(), ranks: %{}, run: nil}

    lanes = Lanes.affected_lanes(Table, root, selection, cap: 4)
    storage = Enum.filter(lanes, fn {name, _, _, _} -> String.starts_with?(name, "storage") end)
    plain = Enum.reject(lanes, &(&1 in storage))

    assert storage |> Enum.flat_map(&files/1) |> Enum.sort() ==
             ["test/tagged_test.exs", "test/template_test.exs"]

    assert Enum.all?(storage, &(files(&1) != []))
    assert plain |> Enum.flat_map(&files/1) |> Enum.sort() == Enum.sort(tests)
  end

  @tag scenario: "testing/FR-1380/S1"
  test "a selection with no file that can hold a tagged test drops the lane", %{tmp_dir: root} do
    project!(root)
    selection = %{tests: @untagged, machine_global: MapSet.new(), ranks: %{}, run: nil}

    lanes = Lanes.affected_lanes(Table, root, selection, cap: 4)

    refute Enum.any?(lanes, fn {name, _, _, _} -> String.starts_with?(name, "storage") end)
    assert lanes |> Enum.flat_map(&files/1) |> Enum.sort() == @untagged
  end

  test "a filter on a tag ExUnit sets on every test narrows nothing" do
    assert OnlyTags.tags(["--only", "storage", "--max-cases", "4"]) == ["storage"]
    assert OnlyTags.tags(["--only", "storage:s3", "--only", "browser"]) == ["storage", "browser"]
    assert OnlyTags.tags(["--only", "storage", "--only", "location:test/a_test.exs:3"]) == []
    assert OnlyTags.tags(["--include", "storage"]) == []
    assert OnlyTags.tags({:script, "run.sh"}) == []
  end

  describe "an item run" do
    # One lane at a time on a pool of the test's own, on a heavy port block of its own.
    setup %{tmp_dir: root} do
      {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
      pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
      on_exit(fn -> Process.exit(pool, :kill) end)
      Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())

      app = Path.join(root, "a")
      File.mkdir_p!(Path.join(app, "test"))

      File.write!(Path.join(app, "mix.exs"), """
      defmodule A.MixProject do
        use Mix.Project

        def project, do: [app: :a, version: "0.1.0", elixir: "~> 1.17", deps: []]
      end
      """)

      File.write!(Path.join(app, "test/test_helper.exs"), "ExUnit.start()\n")

      # Names the tag as a map key, so the source read keeps it, and holds no tagged test.
      File.write!(Path.join(app, "test/plain_test.exs"), """
      defmodule A.PlainTest do
        use ExUnit.Case
        test "reports", do: assert(%{storage: "ok"}.storage == "ok")
      end
      """)

      %{root: root, app: app, pool: pool}
    end

    defp tagged!(app, assertion) do
      File.write!(Path.join(app, "test/tagged_test.exs"), """
      defmodule A.TaggedTest do
        use ExUnit.Case
        @tag :storage
        test "puts", do: assert(#{assertion})
      end
      """)
    end

    defp lanes do
      env = [{"MIX_ENV", "test"}]

      [
        {"storage-1of2", "a", ["--only", "storage", "test/plain_test.exs"], env},
        {"storage-2of2", "a", ["--only", "storage", "test/tagged_test.exs"], env}
      ]
    end

    @tag scenario: "testing/FR-1380/S2"
    test "an item whose filter selects no test passes with zero tests", %{
      root: root,
      app: app,
      pool: pool
    } do
      tagged!(app, "true")

      assert :ok =
               Lanes.run(lanes(), nil, root: root, compile: false, alone_reruns: 1, slots: pool)
    end

    @tag scenario: "testing/FR-1380/S2"
    test "a tagged test that fails still fails its item", %{root: root, app: app, pool: pool} do
      tagged!(app, "false")

      assert_raise Mix.Error, fn ->
        Lanes.run(lanes(), nil, root: root, compile: false, alone_reruns: 1, slots: pool)
      end
    end
  end
end
