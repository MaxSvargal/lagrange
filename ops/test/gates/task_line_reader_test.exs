defmodule Ops.Gates.TaskLineReaderTest do
  # protects: coding-loop/FR-1981 the loop holds no task-line regex of its own.
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules.TaskLineReader

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir) do
    [%{name: "task_line_reader", check: check}] = TaskLineReader.rules()
    check.(dir)
  end

  test "a task-line regex in the loop's lib is named with its line", %{tmp_dir: dir} do
    put(dir, "packages/lagrange_loop/lib/a.ex", ~S"""
    defmodule A do
      @task ~r/^\s*- \[( |x)\] /m
    end
    """)

    assert [%{file: "packages/lagrange_loop/lib/a.ex", line: 2, message: message}] = findings(dir)
    assert message =~ "Gatehouse.OpenSpec.Tasks.line/1"
  end

  test "the reader's calls, other packages and other regexes are not named", %{tmp_dir: dir} do
    put(dir, "packages/lagrange_loop/lib/b.ex", ~S"""
    defmodule B do
      def t(l), do: Gatehouse.OpenSpec.Tasks.line(l)
      @x ~r/^## /
    end
    """)

    put(dir, "packages/gatehouse_openspec/lib/c.ex", ~S"""
    defmodule C do
      @line ~r/^\s*- \[( |x)\]/
    end
    """)

    assert findings(dir) == []
  end
end
