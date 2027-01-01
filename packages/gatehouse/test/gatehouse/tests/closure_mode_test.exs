defmodule Gatehouse.Tests.ClosureModeTest do
  @moduledoc """
  `testing/FR-1298/S3` -- `GATEHOUSE_CLOSURE=module` selects by the module closure again.
  `testing/FR-1298/S4` -- a closure miss names the mode its stale pass was keyed under.
  The mode is part of the key, so a pass recorded under one mode is never read under the other.
  """
  # protects: testing/FR-1298
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinksFixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Recorder
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @test "test/fx/a_test.exs"
  @a "lib/fx/a.ex"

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

  defp project!(root, files) do
    files = Map.merge(%{".gatehouse.exs" => @settings, "mix.lock" => "%{}\n"}, files)
    for {path, body} <- files, do: put!(root, path, body)
    root
  end

  defp put!(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end

  defp test_calling(call, tags \\ "") do
    """
    defmodule Fx.ATest do
      use ExUnit.Case
      #{tags}
      test "a", do: #{call}
    end
    """
  end

  defp graph(root, mode), do: Closure.build(root, mode: mode, ports: %{})

  # The fixture of `testing/FR-1297/S3`: the test reaches `A.f` and not `A.g`.
  defp unreached_g!(root) do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: Fx.B.h()\nend\n",
      "lib/fx/b.ex" => "defmodule Fx.B do\n  def h, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    GitFixture.repo!(root, %{})
    put!(root, @a, "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :changed\nend\n")
    root
  end

  # Runs the recorder over one failed test of `@test` under `selection`'s
  # run file, as a full run's test VM would, and returns the miss lines.
  defp fail_under(selection, root) do
    {:ok, recorder} = GenServer.start_link(Recorder, run: selection.run)

    test = %ExUnit.Test{
      name: :"test a",
      module: Fx.ATest,
      state: {:failed, []},
      time: 1000,
      tags: %{file: Path.join(root, @test)}
    }

    GenServer.cast(recorder, {:test_finished, test})
    GenServer.cast(recorder, {:suite_finished, %{run: 1, async: 0, load: 0}})
    GenServer.stop(recorder)
    Affected.miss_lines(selection)
  end

  @tag scenario: "testing/FR-1298/S3"
  test "the way back", %{tmp_dir: root} do
    unreached_g!(root)
    CodeLinksFixture.record(root, Store.default(root))

    assert Affected.since(graph(root, :node), "HEAD") == []
    assert Affected.since(graph(root, :module), "HEAD") == [{@test, @a}]
  end

  test "a project keeps the module mode by its setting, and the variable wins" do
    settings = Settings.build("/none", closure: :module)

    assert Closure.mode(settings, nil) == :module
    assert Closure.mode(settings, "node") == :node
    assert_raise ArgumentError, ~r/closure:/, fn -> Settings.build("/none", closure: "module") end
  end

  @tag subject: "verification/FR-904"
  test "the links are built in a heap of the process's own floor", %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => "defmodule ModeA do\n  def go, do: 1\nend\n",
      "test/a_test.exs" => test_calling("ModeA.go()")
    })

    parent = self()
    {:min_heap_size, floor} = Process.info(self(), :min_heap_size)

    links =
      Stream.flat_map([:links], fn _ ->
        send(parent, Process.info(self(), :min_heap_size))
        []
      end)

    Closure.build(root, mode: :node, ports: %{}, links: links)

    assert_received {:min_heap_size, ^floor}
  end

  @tag scenario: "testing/FR-1298/S4"
  test "a miss names its mode", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    store = Path.join(root, ".store/fx-test-passes")
    graph = graph(root, :node)
    selection = Affected.selection(graph, store, [@test])
    :ok = Store.record(store, Map.fetch!(Closure.keys_in(graph, [@test]), @test))

    assert fail_under(selection, root) == [
             "closure miss: #{@test} failed under a node key that had passed"
           ]
  end

  test "a pass recorded under one mode is not read under the other", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()", "@moduletag closure: :tree")
    })

    store = Path.join(root, ".store/fx-test-passes")
    module = graph(root, :module)
    node = graph(root, :node)
    :ok = Store.record(store, Map.fetch!(Closure.keys_in(module, [@test]), @test))

    assert Closure.unpassed_in(module, store) == []
    assert Closure.unpassed_in(node, store) == [@test]
  end
end
