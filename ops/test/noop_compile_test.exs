defmodule Ops.NoopCompileTest do
  @moduledoc """
  A no-op `mix compile` at the root rewrites no build file (`testing/FR-1053`).
  Boundary rewrites its view manifest on every run with the same bytes; SCR-001
  of `keep-a-no-op-compile-from-rewriting-the-build` asks to allow that one file.
  """
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag slow: "compiles the workspace twice"
  @moduletag timeout: 900_000

  @root Path.expand("../..", __DIR__)
  @build Path.join(@root, "_build/test")
  @view "compile.boundary_view_v2"
  @env [
    {"MIX_ENV", "test"},
    {"MIX_DEPS_PATH", Path.join(@root, "deps")},
    {"MIX_BUILD_PATH", nil},
    {"MIX_BUILD_ROOT", nil}
  ]

  defp compile(args) do
    {output, status} =
      System.cmd("mix", ["compile" | args], cd: @root, env: @env, stderr_to_stdout: true)

    assert status == 0, output
    output
  end

  defp views do
    for path <- Path.wildcard(Path.join(@build, "lib/*/.mix/#{@view}")),
        into: %{},
        do: {path, :erlang.md5(File.read!(path))}
  end

  @tag subject: "testing/FR-1053/S1"
  test "a second compile with nothing changed consolidates nothing and writes no build file",
       %{tmp_dir: tmp} do
    compile([])
    views = views()

    stamp = Path.join(tmp, "stamp")
    {_, 0} = System.cmd("touch", [stamp])

    output = compile(["--verbose"])

    {newer, 0} = System.cmd("find", [@build, "-newer", stamp, "-type", "f"])
    written = String.split(newer, "\n", trim: true)

    assert Regex.scan(~r/^Consolidated .*$/m, output) == []
    assert Enum.reject(written, &(Path.basename(&1) == @view)) == []
    assert views() == views
  end
end
