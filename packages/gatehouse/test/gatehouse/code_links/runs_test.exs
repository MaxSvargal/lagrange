defmodule Gatehouse.CodeLinks.RunsTest do
  @moduledoc "`testing/FR-12206`: what a run shows and the closure lacks becomes a link, and takes none away."
  # protects: testing/FR-12206, a link only a run shows leaves a test unselected
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks.Runs
  alias Gatehouse.Config
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Coverage
  alias Mix.Tasks.Gatehouse.Reach, as: ReachTask

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @t "test/t_test.exs"
  @rows "ops/baselines/recorded_links.tsv"

  setup %{tmp_dir: root} do
    module = &"defmodule #{&1} do\n  def run, do: #{&2}\nend\n"

    GitFixture.repo!(root, %{
      ".gatehouse.exs" =>
        ~S|[tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], store: "fx-passes"]]|,
      "lib/m.ex" => module.("Shop.M", ":ok"),
      "lib/n.ex" => module.("Shop.N", ":ok"),
      @t => module.("Shop.TTest", "Shop.N.run()"),
      "test/other_test.exs" => module.("Shop.OtherTest", ":ok")
    })

    :ok
  end

  @tag scenario: "testing/FR-12206/S1"
  test "testing/FR-12206/S1 a module that runs again becomes a link", %{tmp_dir: root} do
    shared_run(root, %{@t => ["Shop.M", "Shop.N"]})
    alone(root, %{@t => ["Shop.M", "Shop.N"]})

    assert against(root, ["--write"]) == [
             "missing  #{@t}  Shop.M",
             "gatehouse.reach: 1 missing link(s), 0 to delete"
           ]

    assert rows(root) == ["#{@t}\tShop.M\t#{Date.utc_today()}"]
    assert_received {:alone, @t}

    assert ["  #{@t}  <- lib/m.ex: Shop.M.run", "    #{@t} -> lib/m.ex: Shop.M  recorded" | _] =
             explained(root, "lib/m.ex")

    assert against(root, ["--write"]) == ["gatehouse.reach: 0 missing link(s), 0 to delete"]
    refute_received {:alone, _test}
  end

  @tag scenario: "testing/FR-12206/S2"
  test "testing/FR-12206/S2 a module only the shared run shows is no link", %{tmp_dir: root} do
    shared_run(root, %{@t => ["Shop.M"]})
    alone(root, %{@t => ["Shop.N"]})

    assert against(root, ["--write"]) == ["gatehouse.reach: 0 missing link(s), 0 to delete"]
    assert_received {:alone, @t}
    refute File.exists?(Path.join(root, @rows))
  end

  @tag scenario: "testing/FR-12206/S3"
  test "testing/FR-12206/S3 a module no run shows keeps its link", %{tmp_dir: root} do
    shared_run(root, %{@t => []})
    alone(root, %{})

    assert against(root, ["--write"]) == ["gatehouse.reach: 0 missing link(s), 0 to delete"]
    assert ["  #{@t}  <- lib/n.ex: Shop.N.run" | _] = explained(root, "lib/n.ex")
  end

  @tag scenario: "testing/FR-12206/S4"
  test "testing/FR-12206/S4 a row another source gives is one to delete", %{tmp_dir: root} do
    row!(root, [{@t, "Shop.N"}, {@t, "Shop.M"}])
    shared_run(root, %{})

    assert against(root) == [
             "to delete  #{@t}  Shop.N",
             "gatehouse.reach: 0 missing link(s), 1 to delete"
           ]

    assert length(rows(root)) == 2
  end

  test "a row stays while the other sources give some functions of its module only", %{
    tmp_dir: root
  } do
    row!(root, [{@t, "Shop.N"}])
    one = %{{:source, @t} => %{{"lib/n.ex", {:fun, [:Shop, :N], :run}} => [:compiler]}}
    all = put_in(one, [{:source, @t}, {"lib/n.ex", {:all, [:Shop, :N]}}], [:compiler])

    assert %{missing: [], given: []} = compared(root, one)
    assert %{given: [{@t, "Shop.N"}]} = compared(root, all)
  end

  test "a module whose file the closure holds is not missing", %{tmp_dir: root} do
    file = %{{:source, @t} => %{{"lib/m.ex", :file} => [:module]}}
    row!(root, [])
    assert %{missing: []} = compared(root, file, %{@t => ["Shop.M"]})
  end

  test "a row of a test or a module that is gone gives no link", %{tmp_dir: root} do
    row!(root, [{@t, "Shop.Gone"}, {"test/gone_test.exs", "Shop.M"}])
    assert %{links: links} = closure(root)
    refute Enum.any?(links.links, fn {_from, tos} -> [:recorded] in Map.values(tos) end)
  end

  test "`--write` keeps the head of the file and sorts the rows", %{tmp_dir: root} do
    row!(root, [{"test/z_test.exs", "Shop.Z"}], "# why\n")
    shared_run(root, %{@t => ["Shop.M"]})
    alone(root, %{@t => ["Shop.M"]})
    against(root, ["--write"])

    assert ["# why", @t <> _, "test/z_test.exs" <> _] = lines(root)
  end

  test "a run that records nothing is named and counts no link", %{tmp_dir: root} do
    shared_run(root, %{@t => ["Shop.M"]})

    Config.put_scoped(:mix_test, fn _root, _app, _tests, _env, _ms ->
      {:exit, 1, "starting\n** (Mix) no database\n"}
    end)

    assert against(root, ["--write"]) == [
             "not run  #{@t}: ** (Mix) no database",
             "gatehouse.reach: 0 missing link(s), 0 to delete"
           ]
  end

  test "with no coverage record the reason is printed", %{tmp_dir: root} do
    assert ["gatehouse.reach: no map at refs/gatehouse/coverage" <> _] = against(root)
  end

  test "`--write` goes with `--against-runs` only", %{tmp_dir: root} do
    Config.with_scoped(:root, root, fn ->
      assert_raise Mix.Error, ~r/^usage: /, fn -> ReachTask.run(["--stats", "--write"]) end
    end)
  end

  # Against a closure whose links are `links` and what defines each module.
  defp compared(root, links, ran \\ %{}) do
    closure = closure(root)

    own =
      Map.filter(closure.links.links, fn {from, _tos} ->
        match?({:source, "lib/" <> _}, from)
      end)

    links = Map.merge(own, links)
    edges = Map.new(links, fn {from, tos} -> {from, Map.keys(tos)} end)

    closure = %{
      closure
      | links: %{closure.links | links: links},
        reach: %{closure.reach | edges: edges}
    }

    Runs.compare(closure, ran, fn _test, asked -> {:ok, asked} end)
  end

  defp shared_run(root, tests) do
    head = root |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()
    Coverage.publish(root, head, %{tests: tests, load: %{}})
  end

  # The `mix test` child of a run alone: it leaves the part its formatter writes.
  defp alone(root, modules) do
    test = self()

    Config.put_scoped(:mix_test, fn ^root, "", [file], env, _ms ->
      send(test, {:alone, file})
      {_, dir} = List.keyfind(env, "GATEHOUSE_COVERAGE_DIR", 0)
      assert File.read!(Path.join(dir, "modules")) == "Shop.M"
      part = %{app: "", tests: %{file => Map.fetch!(modules, file)}, load: ["Shop.M"]}
      File.write!(Path.join(dir, "root-1.etf"), :erlang.term_to_binary(part))
      {:exit, 0, ""}
    end)
  end

  defp against(root, args \\ []) do
    Config.with_scoped(:root, root, fn -> ReachTask.run(["--against-runs" | args]) end)
    printed()
  end

  defp closure(root), do: Closure.build(root, mode: :node, ports: %{})

  # What `--explain` prints of the one test the change of `path` selects.
  defp explained(root, path) do
    text = File.read!(Path.join(root, path))
    GitFixture.put!(root, path, String.replace(text, ":ok", ":changed"))
    Affected.select(root, ["--since", "HEAD", "--explain"], graph: closure(root), shared: nil)
    GitFixture.put!(root, path, text)
    assert ["1 of 2 test files selected" | lines] = printed()
    lines
  end

  defp row!(root, links, head \\ "") do
    text = for {test, module} <- links, do: "#{test}\t#{module}\t2026-12-30\n"
    GitFixture.put!(root, @rows, IO.iodata_to_binary([head | text]))
  end

  defp lines(root),
    do: root |> Path.join(@rows) |> File.read!() |> String.split("\n", trim: true)

  defp rows(root), do: Enum.reject(lines(root), &String.starts_with?(&1, "#"))

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end
end
