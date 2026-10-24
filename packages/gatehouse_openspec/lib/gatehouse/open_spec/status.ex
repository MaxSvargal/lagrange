defmodule Gatehouse.OpenSpec.Status do
  @moduledoc """
  A change's `status:` says what state it is in: it is present, in the
  `statuses:` vocabulary, and not `draft` beside a ticked task. `fix/2`
  makes the mechanical moves only: each `renames:` entry, and `draft` ->
  `in-progress` where a box is ticked. A missing `status:` needs a person.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @task_line ~r/^\s*- \[(?<box>[ xX])\]/
  @status_line ~r/^status:[ \t]*(?<status>\S+)[ \t]*$/m

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    root |> Tree.load(settings) |> tree_findings(settings)
  end

  @doc "The offenders of an already read `tree`, as findings."
  @spec tree_findings(Tree.t(), keyword()) :: [Finding.t()]
  def tree_findings(%Tree{} = tree, settings \\ Gatehouse.OpenSpec.settings()) do
    for row <- offenders(tree, settings),
        do: %Finding{rule: "change status", file: row.file, message: reason(row, settings)}
  end

  @doc "Each change of `tree` with its status, ticked flag and verdict."
  def rows(%Tree{} = tree, settings \\ Gatehouse.OpenSpec.settings()) do
    for change <- tree.changes do
      status = status_of(change.yaml)
      ticked? = ticked?(change.tasks)

      %{
        id: change.id,
        file: change.yaml_path,
        status: status,
        ticked?: ticked?,
        verdict: verdict(status, ticked?, settings)
      }
    end
  end

  @doc "The rows of `tree` whose verdict is not `:ok`."
  def offenders(tree, settings \\ Gatehouse.OpenSpec.settings()),
    do: Enum.reject(rows(tree, settings), &(&1.verdict == :ok))

  @doc "The `status:` a `.openspec.yaml` body states, or `nil` when it states none."
  def status_of(body) do
    case Regex.named_captures(@status_line, body) do
      nil -> nil
      %{"status" => status} -> status |> String.trim() |> String.trim(~s("))
    end
  end

  defp ticked?(nil), do: false

  defp ticked?(body) do
    body
    |> String.split("\n")
    |> Enum.any?(fn line ->
      case Regex.named_captures(@task_line, line) do
        %{"box" => box} -> String.downcase(box) == "x"
        nil -> false
      end
    end)
  end

  @doc """
  `:missing` when the field is absent, `:off_vocabulary` when it is a word
  `renames:` rewrites, `:unknown` when it is outside the vocabulary,
  `:draft_with_work` when it says `draft` beside a ticked box, `:ok`
  otherwise.
  """
  def verdict(status, ticked?, settings \\ Gatehouse.OpenSpec.settings())
  def verdict(nil, _ticked?, _settings), do: :missing

  def verdict(status, ticked?, settings) do
    cond do
      Map.has_key?(settings[:renames], status) -> :off_vocabulary
      status not in settings[:statuses] -> :unknown
      status == "draft" and ticked? -> :draft_with_work
      true -> :ok
    end
  end

  @doc """
  Rewrites each mechanical offender's `status:` line under `root` and
  returns the offenders left for a person.
  """
  def fix(root, offenders, settings \\ Gatehouse.OpenSpec.settings()) do
    Enum.flat_map(offenders, fn row ->
      case replacement(row, settings) do
        nil ->
          [row]

        status ->
          path = Path.join(root, row.file)
          File.write!(path, String.replace(File.read!(path), @status_line, "status: #{status}"))
          []
      end
    end)
  end

  @doc "The status `fix/3` writes for `row`, or `nil` when it needs a person."
  def replacement(%{verdict: :off_vocabulary, status: status} = row, settings) do
    renamed = Map.fetch!(settings[:renames], status)

    case verdict(renamed, row.ticked?, settings) do
      :draft_with_work -> "in-progress"
      _ -> renamed
    end
  end

  def replacement(%{verdict: :draft_with_work}, _settings), do: "in-progress"
  def replacement(_row, _settings), do: nil

  @doc "Why `row` fails, in words."
  def reason(row, settings \\ Gatehouse.OpenSpec.settings())
  def reason(%{verdict: :missing}, _settings), do: "no `status:` field"

  def reason(%{verdict: :off_vocabulary, status: s}, settings),
    do: "`#{s}` is not a state (was it #{Map.fetch!(settings[:renames], s)}?)"

  def reason(%{verdict: :unknown, status: s}, settings),
    do: "`#{s}` is not in the vocabulary #{Enum.join(settings[:statuses], " | ")}"

  def reason(%{verdict: :draft_with_work}, _settings), do: "`draft`, with work already ticked"
end
