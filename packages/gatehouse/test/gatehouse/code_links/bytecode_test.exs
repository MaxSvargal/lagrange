defmodule Gatehouse.CodeLinks.BytecodeTest do
  @moduledoc "`testing/FR-12208`: the calls of a compiled package with no compiler events are read from its bytecode."
  # protects: testing/FR-12208
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.PackageSurface.Callers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @worker """
  defmodule Fr12208.Worker do
    def run(a), do: a
    def run(a, b), do: {a, b}
  end
  """

  @caller """
  defmodule Fr12208.Caller do
    alias Fr12208.Worker

    def remote, do: Worker.run(1)
    def captured, do: &Worker.run/2
    def local, do: {helper(), &helper/0}
    def tuple, do: {Worker, :run, [1, 2]}
    def built, do: Ash.Changeset.for_create(Fr12208.Post, :publish, %{})

    def default(a, b \\\\ 1), do: {a, b}

    defp helper, do: :ok
  end
  """

  setup %{tmp_dir: tmp} do
    kept = Code.get_compiler_option(:debug_info)
    on_exit(fn -> Code.put_compiler_option(:debug_info, kept) end)
    {:ok, package: Path.join(tmp, "pkg"), ebin: Path.join(tmp, "ebin")}
  end

  defp compile!(package, ebin, files, debug_info \\ true) do
    Code.put_compiler_option(:debug_info, debug_info)

    paths =
      for {rel, body} <- files do
        path = Path.join(package, rel)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, body)
        path
      end

    File.mkdir_p!(ebin)
    opts = [return_diagnostics: true]
    {:ok, _modules, _diagnostics} = Kernel.ParallelCompiler.compile_to_path(paths, ebin, opts)
  end

  test "testing/FR-12208/S1 bytecode with no events", %{package: package, ebin: ebin} do
    compile!(package, ebin, [{"lib/worker.ex", @worker}, {"lib/caller.ex", @caller}])
    data = Callers.read(%{package => ebin})

    called = fn name, arity ->
      data.graph.edges |> Map.get({Fr12208.Caller, name, arity}, MapSet.new()) |> Enum.sort()
    end

    assert called.(:remote, 0) == [{Fr12208.Worker, :run, 1}]
    assert called.(:captured, 0) == [{Fr12208.Worker, :run, 2}]
    assert called.(:local, 0) == [{Fr12208.Caller, :helper, 0}]
    assert called.(:tuple, 0) == [{Fr12208.Worker, :run, 2}]

    assert data.actions == %{
             {Fr12208.Post, :publish} => MapSet.new([{Fr12208.Caller, :built, 0}])
           }

    assert data.calls[{Fr12208.Worker, :run, 2}] == MapSet.new([Fr12208.Caller])
    refute is_map_key(data.calls, {Fr12208.Caller, :default, 2})
  end

  test "a module whose bytecode holds no definitions is named", %{package: package, ebin: ebin} do
    compile!(package, ebin, [{"lib/kept.ex", "defmodule Fr12208.Kept, do: nil"}])
    compile!(package, ebin, [{"lib/bare.ex", "defmodule Fr12208.Bare, do: nil"}], false)

    said =
      capture_io(:stderr, fn ->
        assert Map.keys(Callers.read(%{package => ebin}).modules) == [Fr12208.Kept]
      end)

    assert said =~ "Fr12208.Bare"
    refute said =~ "Fr12208.Kept"
  end

  test "testing/FR-12208/S2 one reader of bytecode" do
    root = Path.expand("../../../../..", __DIR__)

    files =
      for glob <- ["packages/*/{lib,priv}/**/*.ex", "ops/lib/**/*.ex"],
          path <- Path.wildcard(Path.join(root, glob)),
          do: path

    readers =
      for path <- files,
          File.read!(path) =~ ~r/:debug_info_v1|\[:(debug_info|abstract_code)|\.debug_info\(/,
          do: Path.relative_to(path, root)

    assert "packages/gatehouse/lib/gatehouse/doctests.ex" in Enum.map(
             files,
             &Path.relative_to(&1, root)
           )

    assert readers == ["packages/gatehouse/lib/gatehouse/code_links/bytecode.ex"]
  end
end
