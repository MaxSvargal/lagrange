defmodule Ops.Gates.SourceRules.TaskLineReader do
  @moduledoc """
  The loop reads a `tasks.md` line only through `Gatehouse.OpenSpec.Tasks.line/1`
  (`coding-loop/FR-1981`): a regex of its own drifts from the reader's boxes,
  as `- [~]` did, and an in-progress task then reads as gone or as ticked.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @rule "task_line_reader"
  @globs ["packages/lagrange_loop/lib/**/*.ex"]
  @task_regex ~r/~r.*- \\\[/
  @message "parses a tasks.md line with a regex of its own: read it through " <>
             "`Gatehouse.OpenSpec.Tasks.line/1` (`coding-loop/FR-1981`)"

  @impl true
  def rules, do: [rule(@rule, &check/1)]

  defp check(root) do
    for rel <- files(root, @globs),
        {line, at} <- root |> Path.join(rel) |> File.read!() |> lines(),
        line =~ @task_regex,
        do: %{file: rel, line: at, message: @message}
  end

  defp lines(source), do: source |> String.split("\n") |> Enum.with_index(1)
end
