defmodule Gatehouse.OpenSpec.PendingGraders do
  @moduledoc """
  A grader a contract run leaves out carries `@tag pending: "<task> ..."`
  naming an unticked task of its own change.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @pending ~r/@(?:module|describe)?tag\s+pending:\s*"([^"]*)"/

  @impl true
  def findings(root), do: root |> Tree.load() |> tree_findings()

  @doc "The pending tags of an already read `tree` with no open task, as findings."
  @spec tree_findings(Tree.t()) :: [Finding.t()]
  def tree_findings(%Tree{root: root} = tree) do
    for change <- tree.changes,
        {file, reason} <- tags(root, change.dir),
        !open_task?(change.tasks, reason),
        do: finding(file, "`pending: #{inspect(reason)}` names no unticked task of #{change.id}")
  end

  defp finding(file, message), do: %Finding{rule: "pending graders", file: file, message: message}

  @doc "Each `pending:` reason in the contract tests under `dir`, as `{file, reason}`."
  def tags(root \\ ".", dir) do
    for file <-
          root
          |> Path.join(dir)
          |> Path.join("contract/**/*_test.exs")
          |> Path.wildcard()
          |> Enum.sort(),
        [_, reason] <- Regex.scan(@pending, File.read!(file)),
        do: {Path.relative_to(file, root), reason}
  end

  defp open_task?(nil, _reason), do: false

  defp open_task?(tasks, reason) do
    case Regex.run(~r/^(\d+(?:\.\d+)+)/, reason) do
      [_, id] ->
        tasks
        |> Gatehouse.OpenSpec.Tasks.parse()
        |> Enum.any?(&(&1.id == id and &1.box in [:open, :in_progress]))

      _ ->
        false
    end
  end
end
