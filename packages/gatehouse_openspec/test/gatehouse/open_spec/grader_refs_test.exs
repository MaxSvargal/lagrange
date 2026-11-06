defmodule Gatehouse.OpenSpec.GraderRefsTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.GraderRefs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @grader "openspec/changes/a-change/contract/a_test.exs"

  defp body(module) do
    """
    defmodule #{module} do
      @moduledoc "A module a grader reads."
    #{Enum.map_join(1..20, "\n", &"  def f#{&1}, do: #{&1}")}
    end
    """
  end

  defp repo(root, grader) do
    git_init(root)
    put(root, "lib/old_name.ex", body("Old.Name"))
    put(root, @grader, grader)
    commit(root, "one")
  end

  test "a renamed module's reference is rewritten to the new module", %{tmp_dir: root} do
    repo(root, "test \"reads\", do: assert source_of(Old.Name) =~ \"f1\"\n")
    git(root, ~w(mv lib/old_name.ex lib/new_name.ex))
    File.write!(Path.join(root, "lib/new_name.ex"), body("New.Name"))
    git(root, ~w(commit -q --no-verify -a -m rename))

    assert [%{module: "Old.Name"}] = GraderRefs.stale(root)

    result = GraderRefs.fix(root)
    after_fix = File.read!(Path.join(root, @grader))

    assert after_fix =~ "source_of(New.Name)"
    refute after_fix =~ "Old.Name"
    assert [%{from: "Old.Name", to: "New.Name"}] = result.rewritten
    assert GraderRefs.findings(root) == []
  end

  test "a deleted module is left, and named with its grader and line", %{tmp_dir: root} do
    grader = "# a grader\ntest \"reads\", do: assert source_of(Gone.Module) =~ \"x\"\n"
    repo(root, grader)

    result = GraderRefs.fix(root)

    assert File.read!(Path.join(root, @grader)) == grader
    assert result.rewritten == []
    assert [%{file: @grader, line: 2, module: "Gone.Module"}] = result.unresolved
    assert GraderRefs.report(result) =~ "#{@grader}:2"

    assert [finding] = GraderRefs.findings(root)
    assert {finding.file, finding.line} == {@grader, 2}
    assert finding.message =~ "Gone.Module"
  end

  test "the graders come from the graders: globs", %{tmp_dir: root} do
    repo(root, "")
    put(root, "test/a_test.exs", "source_of(Gone.Module)\n")
    config(root, graders: ["test/**/*_test.exs"])
    commit(root, "graders")

    assert [%{file: "test/a_test.exs"}] = GraderRefs.findings(root)
  end
end
