# protects: testing/FR-1381
defmodule Gatehouse.Tests.CoverageTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Coverage
  alias Gatehouse.Tests.CoverageRecorder

  @a "test/shop/a_test.exs"
  @b "test/shop/b_test.exs"
  @c "test/shop/c_test.exs"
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
          {:suite_finished, %{"Shop.H" => 1, "Shop.X" => 1, "Shop.T" => 1}}
        ],
        app: "packages/shop",
        reading: %{"Shop.H" => 1},
        loaded: ["Shop.Application"]
      )

    assert part.app == "packages/shop"
    assert part.tests == %{@a => ["Shop.X"]}
    assert part.load == ["Shop.Application", "Shop.H", "Shop.T"]
  end

  test "parts of one file from two VMs merge" do
    one = %{app: "", tests: %{@a => ["Shop.X"]}, load: ["Shop.H"]}
    two = %{app: "", tests: %{@a => ["Shop.Y"], @b => ["Shop.Y"]}, load: ["Shop.G"]}

    assert Coverage.merge([one, two]) == %{
             tests: %{@a => ["Shop.X", "Shop.Y"], @b => ["Shop.Y"]},
             load: %{"" => ["Shop.G", "Shop.H"]}
           }
  end

  describe "the coverage formatter" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    # The reader returns these in turn: at the start, at the module's start
    # and finish, and at the suite's end, where `Shop.Late` first grew.
    @readings [%{}, %{}, %{"Shop.X" => 1}, %{"Shop.X" => 1, "Shop.Late" => 1}]

    test "writes the VM's part at the suite's end, the load set included", %{tmp_dir: dir} do
      root = Path.join(dir, "repo")
      {:ok, readings} = Agent.start_link(fn -> @readings end)
      reader = fn -> Agent.get_and_update(readings, fn [one | rest] -> {one, rest} end) end

      {:ok, state} =
        CoverageRecorder.init(
          coverage: [
            dir: Path.join(dir, "parts"),
            root: root,
            app: "packages/shop",
            loaded: ["Shop.Application"],
            reader: reader
          ]
        )

      module = %ExUnit.TestModule{
        name: ATest,
        file: Path.join(root, "packages/shop/test/shop/a_test.exs")
      }

      events = [
        {:module_started, module},
        {:module_finished, module},
        {:suite_finished, %{run: 0, async: 0, load: 0}}
      ]

      Enum.reduce(events, state, fn event, state ->
        {:noreply, state} = CoverageRecorder.handle_cast(event, state)
        state
      end)

      assert [part_file] = Path.wildcard(Path.join([dir, "parts", "*.etf"]))
      assert Path.basename(part_file) == "packages-shop-#{System.pid()}.etf"

      assert part_file |> File.read!() |> :erlang.binary_to_term() == %{
               app: "packages/shop",
               tests: %{"packages/shop/test/shop/a_test.exs" => ["Shop.X"]},
               load: ["Shop.Application", "Shop.Late"]
             }
    end
  end

  describe "what the formatter counts" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    defp start!(dir, reader) do
      opts = [dir: Path.join(dir, "parts"), root: dir, reader: reader]

      start_supervised!(%{
        id: CoverageRecorder,
        start: {GenServer, :start_link, [CoverageRecorder, [coverage: opts]]}
      })
    end

    defp written(dir, pid) do
      :sys.get_state(pid)
      [part] = Path.wildcard(Path.join([dir, "parts", "*.etf"]))
      part |> File.read!() |> :erlang.binary_to_term()
    end

    defp module(dir, name, file), do: %ExUnit.TestModule{name: name, file: Path.join(dir, file)}

    test "a module that ended before its events were read still has its test file",
         %{tmp_dir: dir} do
      ran = :counters.new(1, [])

      pid =
        start!(dir, fn ->
          if :counters.get(ran, 1) == 0, do: %{}, else: %{"Shop.X" => 1, "Shop.Y" => 1}
        end)

      a = module(dir, ATest, @a)
      b = module(dir, BTest, @b)
      :ok = :sys.suspend(pid)

      for event <- [
            {:module_started, a},
            {:module_finished, a},
            {:module_started, b},
            {:module_finished, b},
            {:suite_finished, %{}}
          ],
          do: GenServer.cast(pid, event)

      :counters.add(ran, 1, 1)
      :ok = :sys.resume(pid)

      assert written(dir, pid).tests == %{@a => ["Shop.X", "Shop.Y"], @b => ["Shop.X", "Shop.Y"]}
    end

    test "what a test file ran while a reading was taken is its own", %{tmp_dir: dir} do
      [a, b, c] =
        for {name, file} <- [{ATest, @a}, {BTest, @b}, {CTest, @c}], do: module(dir, name, file)

      {:ok, taken} = Agent.start_link(fn -> 0 end)

      # `Shop.A` and `Shop.C` run after the reading that is taken meanwhile.
      reader = fn ->
        case Agent.get_and_update(taken, &{&1, &1 + 1}) do
          1 ->
            GenServer.cast(self(), {:module_finished, a})
            %{}

          2 ->
            for event <- [{:module_finished, b}, {:module_started, c}, {:module_finished, c}],
                do: GenServer.cast(self(), event)

            GenServer.cast(self(), {:suite_finished, %{}})
            %{"Shop.A" => 1}

          0 ->
            %{}

          _last ->
            %{"Shop.A" => 1, "Shop.C" => 1}
        end
      end

      opts = [dir: Path.join(dir, "parts"), root: dir, reader: reader]
      {:ok, state} = CoverageRecorder.init(coverage: opts)

      for event <- [{:module_started, a}, {:module_started, b}], reduce: state do
        state -> event |> CoverageRecorder.handle_cast(state) |> elem(1)
      end

      [part] = Path.wildcard(Path.join([dir, "parts", "*.etf"]))
      assert %{tests: tests, load: []} = part |> File.read!() |> :erlang.binary_to_term()
      both = ["Shop.A", "Shop.C"]
      assert tests == %{@a => ["Shop.A"], @b => both, @c => both}
    end

    test "what a test helper ran before the first reading is in the load set", %{tmp_dir: dir} do
      pid = start!(dir, fn -> %{"Shop.Helper" => 1, "Shop.Idle" => 0} end)
      GenServer.cast(pid, {:suite_finished, %{}})

      assert written(dir, pid).load == ["Shop.Helper"]
    end

    test "the recorder's own modules are loaded, not counted" do
      {beams, loaded} = CoverageRecorder.plan(Gatehouse.Config.root())
      counted = Enum.map(beams, &Path.basename(&1, ".beam"))

      assert "Elixir.Gatehouse.Config" in counted

      for own <- [Coverage, CoverageRecorder] do
        refute Atom.to_string(own) in counted
        assert inspect(own) in loaded
      end
    end

    test "a run asked for some modules counts those alone" do
      asked = ["Gatehouse.Config", "Gatehouse.Tests.Coverage", "Gatehouse.Gone"]
      {beams, _loaded} = CoverageRecorder.plan(Gatehouse.Config.root(), asked)
      assert Enum.map(beams, &Path.basename/1) == ["Elixir.Gatehouse.Config.beam"]
    end
  end

  describe "mix gatehouse.coverage.record" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "merges the part each VM wrote", %{tmp_dir: dir} do
      for {name, part} <- [
            {"root-1.etf", %{app: "", tests: %{@a => ["Shop.X"]}, load: ["Shop.A"]}},
            {"root-2.etf", %{app: "", tests: %{@a => ["Shop.Y"], @b => []}, load: ["Shop.B"]}}
          ],
          do: File.write!(Path.join(dir, name), :erlang.term_to_binary(part))

      assert CoverageRecorder.assemble(dir) == %{
               tests: %{@a => ["Shop.X", "Shop.Y"], @b => []},
               load: %{"" => ["Shop.A", "Shop.B"]}
             }
    end

    test "a run that wrote no part ends with no map", %{tmp_dir: dir} do
      assert_raise Mix.Error, ~r"no test VM wrote", fn -> CoverageRecorder.assemble(dir) end
    end
  end

  test "the attach keeps the variable that turns recording on" do
    assert "GATEHOUSE_COVERAGE_DIR" in Gatehouse.Tests.CallerEnv.kept()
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
