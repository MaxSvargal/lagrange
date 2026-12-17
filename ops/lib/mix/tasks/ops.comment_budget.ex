defmodule Mix.Tasks.Ops.CommentBudget do
  @shortdoc "Lists every block over the comment budget under the paths"

  @moduledoc """
  List every block over the comment budget in the `.ex` and `.exs` files under
  the paths, including untouched files. Overruns are advisory. From the
  repository root:

      mix ops.comment_budget PATH...
  """
  use Mix.Task

  alias Ops.Gates.SourceRules.CommentBudget

  @impl Mix.Task
  def run(paths) do
    root = File.cwd!()

    files = Gatehouse.SourceRules.listed(root, Enum.map(paths, &Path.join(&1, "**/*.{ex,exs}")))

    case CommentBudget.overruns(root, files) do
      [] ->
        Mix.shell().info("comment_budget: #{length(files)} files hold the budget")

      found ->
        for %{file: file, line: line, message: message} <- found,
            do: Mix.shell().info("#{file}:#{line}: #{message}")

        :ok
    end
  end
end
