defmodule Gatehouse.Tests.CensusTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-1907, the weekly census of test boundaries per package
  # guards: a `cmd:` option given a value counted as a stand-in

  alias Gatehouse.Tests.Census

  @files %{
    "stand_in_fn_test.exs" => """
    defmodule A.StandInFnTest do
      use ExUnit.Case
      test "a", do: assert(A.run(cmd: fn _args -> {"", 0} end))
    end
    """,
    "stand_in_exe_test.exs" => """
    defmodule A.StandInExeTest do
      use ExUnit.Case
      @tag tmp_dir: true
      test "b", %{tmp_dir: dir} do
        path = Path.join(dir, "git")
        File.write!(path, "#!/bin/sh\\nexit 0\\n")
        File.chmod!(path, 0o755)
      end
    end
    """,
    "real_git_test.exs" => """
    defmodule A.RealGitTest do
      use ExUnit.Case
      test "c" do
        {_, 0} = System.cmd("git", ["--version"])
        assert A.run(cmd: "git")
      end
    end
    """,
    "real_boundary_test.exs" => """
    defmodule A.RealBoundaryTest do
      use ExUnit.Case
      @tag real_boundary: :mix
      test "d", do: assert(true)
    end
    """
  }

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "coding-loop/FR-1907/S1"
  test "coding-loop/FR-1907/S1 the census counts stand-ins and real boundaries", %{tmp_dir: root} do
    test_dir = Path.join(root, "packages/demo/test/demo")
    File.mkdir_p!(test_dir)
    for {name, body} <- @files, do: File.write!(Path.join(test_dir, name), body)
    File.write!(Path.join(root, "packages/demo/test/test_helper.exs"), "ExUnit.start()\n")

    assert Census.rows(root) == [
             %{package: "demo", files: 4, stand_in: 2, real: 2, real_boundary: 1}
           ]

    out = ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Gatehouse.Tests.Census.run([root]) end)
    assert out =~ ~r/^demo\s+4\s+2\s+2\s+1$/m
  end
end
