defmodule Ops.Gates.SameCodeTest do
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @base """
  defmodule A do
    @moduledoc \"\"\"
    A long moduledoc
    over two lines.
    \"\"\"

    # a comment
    # another comment

    @doc "Adds one."
    def f(x), do: x + 1

    def g(x), do: x * 2

    attributes do
      description "the A resource"
    end
  end
  """

  @trimmed """
  defmodule A do
    @moduledoc "Short."

    @doc "One."
    def f(x), do: x + 1

    def g(x), do: x * 2

    attributes do
      description "the A resource"
    end
  end
  """

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp commit(dir, body) do
    File.write!(Path.join(dir, "lib/a.ex"), body)
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "c"])
  end

  defp run(dir) do
    cwd = File.cwd!()
    File.cd!(dir)

    try do
      Mix.Tasks.Ops.SameCode.run(["HEAD~1", "lib"])
    after
      File.cd!(cwd)
    end
  end

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib"))
    git(dir, ["init", "-b", "main", "-q"])
    commit(dir, @base)
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  test "deleting comments and shortening docs passes", %{tmp_dir: dir} do
    commit(dir, @trimmed)
    run(dir)
    assert_received {:mix_shell, :info, ["same_code: " <> _]}
  end

  test "a changed expression, a deleted function or an edited description fails, naming the file",
       %{tmp_dir: dir} do
    for body <- [
          String.replace(@trimmed, "x + 1", "x + 2"),
          String.replace(@trimmed, "\n  def g(x), do: x * 2\n", ""),
          String.replace(@trimmed, "the A resource", "the A thing")
        ] do
      commit(dir, body)
      error = assert_raise Mix.Error, fn -> run(dir) end
      assert error.message =~ "lib/a.ex"
      git(dir, ["reset", "-q", "--hard", "HEAD~1"])
    end
  end
end
