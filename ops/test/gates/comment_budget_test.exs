defmodule Ops.Gates.CommentBudgetTest do
  use ExUnit.Case, async: false

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp comment(count, first \\ "note"),
    do:
      Enum.map_join(1..count, "\n", fn n -> "  # #{if n == 1, do: first, else: "line"} #{n}" end)

  defp moduledoc(count),
    do: "  @moduledoc \"\"\"\n" <> Enum.map_join(1..count, "\n", &"  line #{&1}") <> "\n  \"\"\""

  defp module(body), do: "defmodule M do\n#{body}\n  def f, do: :ok\nend\n"

  defp repo(dir) do
    put(dir, "packages/p/lib/old.ex", module(comment(14)))
    git(dir, ["init", "-b", "main", "-q"])
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base"])
  end

  defp findings(dir), do: SourceRules.findings(dir, "comment_budget")

  defp lines(dir), do: for(%{file: file, line: line} <- findings(dir), do: {file, line})

  test "a diff over the budget gets one finding per block, at the block's first line",
       %{tmp_dir: dir} do
    repo(dir)
    put(dir, "packages/p/lib/c13.ex", module(comment(13)))
    put(dir, "packages/p/lib/m41.ex", module(moduledoc(41)))
    put(dir, "packages/p/test/m26_test.exs", module(moduledoc(26)))
    put(dir, "packages/p/lib/w4.ex", module(comment(4, "⚠️ trap")))
    put(dir, "packages/p/lib/two.ex", module(comment(2, "⚠️ one") <> "\n  # ⚠️ two"))

    assert Enum.all?(findings(dir), &(&1[:report] == true))

    assert Enum.sort(lines(dir)) ==
             Enum.sort([
               {"packages/p/lib/c13.ex", 2},
               {"packages/p/lib/m41.ex", 2},
               {"packages/p/test/m26_test.exs", 2},
               {"packages/p/lib/w4.ex", 2},
               {"packages/p/lib/two.ex", 2}
             ])
  end

  test "blocks inside the budget, long-tagged, a Mix task page and untouched ones pass",
       %{tmp_dir: dir} do
    repo(dir)
    put(dir, "packages/p/lib/long.ex", module(comment(13, "lint.comments:long")))
    put(dir, "packages/p/lib/tagged.ex", module("  # lint.comments:long\n" <> moduledoc(60)))
    put(dir, "packages/p/lib/mix/tasks/t.ex", module(moduledoc(60)))

    put(
      dir,
      "packages/p/lib/ok.ex",
      module(moduledoc(40) <> "\n" <> comment(3, "⚠️ trap") <> "\n  def g, do: 1\n" <> comment(12))
    )

    put(dir, "packages/p/test/ok_test.exs", module(moduledoc(25)))

    assert findings(dir) == []
  end

  test "a line added to an over-budget block counts, one added beside it does not",
       %{tmp_dir: dir} do
    repo(dir)
    path = "packages/p/lib/old.ex"
    put(dir, path, String.replace(module(comment(14)), "  def f", "  def g, do: 1\n  def f"))
    assert findings(dir) == []

    put(dir, path, String.replace(module(comment(14)), "  # line 14", "  # line 14\n  # more"))
    assert [{^path, 2}] = lines(dir)
  end

  test "mix ops.comment_budget lists every overrun under the paths, touched or not",
       %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/a.ex", module(comment(13)))
    put(dir, "packages/pkg/lib/b.ex", module(moduledoc(41)))
    cwd = File.cwd!()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    File.cd!(dir)

    try do
      assert :ok = Mix.Tasks.Ops.CommentBudget.run(["packages/pkg"])
      assert_received {:mix_shell, :info, [a]}
      assert_received {:mix_shell, :info, [b]}

      assert Enum.sort([a, b]) |> Enum.map(&String.slice(&1, 0, 24)) ==
               ["packages/pkg/lib/a.ex:2:", "packages/pkg/lib/b.ex:2:"]

      File.write!(Path.join(dir, "packages/pkg/lib/a.ex"), module(comment(12)))
      File.write!(Path.join(dir, "packages/pkg/lib/b.ex"), module(moduledoc(40)))
      Mix.Tasks.Ops.CommentBudget.run(["packages/pkg"])
      assert_received {:mix_shell, :info, [pass]}
      assert pass =~ "comment_budget: "
    after
      File.cd!(cwd)
    end
  end
end
