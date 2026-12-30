defmodule Gatehouse.RawFileTest do
  @moduledoc """
  `Gatehouse.RawFile` answers as `File` and `Path.wildcard/2` do, without a
  call to the node's file server.
  """
  # Sync: node_global -- it traces the node's file server, which one tracer at a time can do.
  use ExUnit.Case, async: false
  # guards: a whole-tree walk through the node's single file server made every other
  # test's file call wait behind it; the walks read in the caller instead
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.RawFile

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib/deep"))
    File.mkdir_p!(Path.join(dir, ".hidden"))
    File.write!(Path.join(dir, "lib/a.ex"), "a")
    File.write!(Path.join(dir, "lib/deep/b.ex"), "b")
    File.write!(Path.join(dir, "lib/.dot.ex"), "dot")
    File.write!(Path.join(dir, ".hidden/c.ex"), "c")
    :ok
  end

  test "a touched file has the time now and keeps its contents and mode", %{tmp_dir: dir} do
    a = Path.join(dir, "lib/a.ex")
    File.chmod!(a, 0o640)
    mode = File.stat!(a).mode
    File.touch!(a, 1_000_000)

    assert RawFile.touch(a) == :ok
    assert %{mode: ^mode, mtime: mtime} = File.stat!(a, time: :posix)
    assert_in_delta mtime, System.os_time(:second), 60
    assert File.read!(a) == "a"
    assert RawFile.touch(Path.join(dir, "lib/none.ex")) == {:error, :enoent}
  end

  test "each answer is the one File and Path.wildcard give", %{tmp_dir: dir} do
    a = Path.join(dir, "lib/a.ex")
    missing = Path.join(dir, "lib/none.ex")

    assert RawFile.read(a) == File.read(a)
    assert RawFile.read(missing) == File.read(missing)
    assert RawFile.read!(a) == "a"
    assert_raise File.Error, fn -> RawFile.read!(missing) end

    for path <- [a, missing, Path.join(dir, "lib")] do
      assert RawFile.regular?(path) == File.regular?(path)
      assert RawFile.dir?(path) == File.dir?(path)
      assert RawFile.exists?(path) == File.exists?(path)
    end

    for glob <- ["**/*.ex", "lib/**/*.ex", "lib/*.{ex,exs}", "*"],
        opts <- [[], [match_dot: true]] do
      glob = Path.join(dir, glob)
      assert RawFile.wildcard(glob, opts) == Path.wildcard(glob, opts), "#{glob} #{inspect(opts)}"
    end
  end

  # The code that walks a whole tree, each with the lines of it that do: the test graph,
  # the gate that picks its guards, and the skill check that reads every change's specs.
  @walkers [
    {Path.expand("../../lib/gatehouse/tests/closure.ex", __DIR__), ~r//},
    {Path.expand("../../../../ops/lib/gates/runs.ex", __DIR__), ~r/graph\.root/},
    {Path.expand("../../../../ops/test/support/skill_names.ex", __DIR__), ~r//}
  ]

  test "a whole-tree walk reads through RawFile, never the file server's calls" do
    served = ~r/\b(?:File\.(?:read!?|regular\?|exists\?|dir\?)|Path\.wildcard)\(|System\.cmd\("/

    for {path, walking} <- @walkers, File.regular?(path) do
      hits =
        for {line, number} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
            Regex.match?(walking, line),
            Regex.match?(served, line),
            do: "#{Path.basename(path)}:#{number}: #{String.trim(line)}"

      assert hits == []
    end
  end

  test "none of them calls the node's file server", %{tmp_dir: dir} do
    a = Path.join(dir, "lib/a.ex")
    git = RawFile.executable("git")
    server = Process.whereis(:file_server_2)
    me = self()

    :erlang.trace(server, true, [:receive])

    try do
      RawFile.read(a)
      RawFile.regular?(a)
      RawFile.dir?(dir)
      RawFile.exists?(a)
      RawFile.wildcard(Path.join(dir, "**/*.ex"), match_dot: true)
      RawFile.executable("git")
      System.cmd(git, ["--version"])
    after
      :erlang.trace(server, false, [:receive])
    end

    calls =
      Stream.repeatedly(fn ->
        receive do
          {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} -> request
          {:trace, ^server, :receive, _other} -> :other
        after
          100 -> :done
        end
      end)
      |> Enum.take_while(&(&1 != :done))
      |> Enum.reject(&(&1 == :other))

    assert calls == []
  end
end
