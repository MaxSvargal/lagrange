defmodule Gatehouse.LinesPerTaskTest do
  # protects: the lines a branch adds per ticked task are reported, an archived change ticks nothing
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-12198/S1"
  test "two ticked tasks, 120 lib and 48 test lines", %{tmp_dir: dir} do
    done = Enum.map_join(1..9, "\n", &"- [x] 1.#{&1} Task #{&1}") <> "\n"
    put(dir, ".gatehouse.exs", ~s([base: "main"]))
    put(dir, "lib/a.ex", lines(10))
    put(dir, "openspec/changes/old/tasks.md", done)
    put(dir, "openspec/changes/c/tasks.md", "- [ ] 1.1 A\n- [ ] 1.2 B\n- [ ] 1.3 C\n")
    git(dir, ["init", "-q", "-b", "main"])
    commit(dir)
    assert Gatehouse.LinesPerTask.describe(dir) == nil

    git(dir, ["checkout", "-q", "-b", "work"])
    assert Gatehouse.LinesPerTask.describe(dir) == nil

    File.rm!(Path.join(dir, "lib/a.ex"))
    put(dir, "packages/p/lib/b.ex", String.duplicate("b\n", 130))
    put(dir, "packages/p/test/b_test.exs", lines(48))
    put(dir, "openspec/changes/c/tasks.md", "- [x] 1.1 A\n- [x] 1.2 B\n- [ ] 1.3 C\n")
    put(dir, "openspec/changes/archive/old/tasks.md", done)
    File.rm!(Path.join(dir, "openspec/changes/old/tasks.md"))
    commit(dir)

    assert Gatehouse.LinesPerTask.describe(dir) ==
             "lib +130 -10, test +48 -0, ticked tasks 2, 60 lib lines per task, 0.4 test lines per lib line"

    assert {:ok, %{"lines" => "lib +130" <> _} = report} = Gatehouse.LaneReport.write(dir)
    assert Gatehouse.LaneReport.describe(report) =~ "\nlines: lib +130 -10"
  end

  defp lines(n), do: Enum.map_join(1..n, &"line #{&1}\n")

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(dir) do
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "c"])
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
