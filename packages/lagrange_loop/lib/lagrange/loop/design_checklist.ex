defmodule Lagrange.Loop.DesignChecklist do
  @moduledoc """
  The design-decision and tenant-field subjects of a review
  (`coding-loop/FR-2178`): the `D<n>` ids a task of the change cites and the
  tenant fields the diff adds or changes, the prompt lines that list them,
  and the blocking findings an answer that is missing, `departed`, `missing`
  or an `scr` that is not accepted becomes.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @default_fields ["tenant_id"]

  @type subjects :: %{decisions: [String.t()], fields: [String.t()]}

  @doc "The subjects of `change`'s review in `worktree`, with the diff against `base`."
  @spec subjects(Path.t(), String.t(), String.t()) :: subjects()
  def subjects(worktree, change, base) do
    %{
      decisions: decisions(worktree, change),
      fields: fields(worktree, Git.run!(worktree, ["diff", base <> "...HEAD"]))
    }
  end

  @doc "The prompt lines that list `subjects` and the answers the verdict's `checklist` takes."
  @spec prompt(subjects()) :: String.t()
  def prompt(%{decisions: [], fields: []}), do: ""

  def prompt(%{decisions: decisions, fields: fields}) do
    """

    Also answer these subjects in the verdict's `checklist`, one entry each with `subject`, `answer` and `evidence`:
    #{decision_lines(decisions)}#{field_lines(fields)}\
    """
  end

  defp decision_lines([]), do: ""

  defp decision_lines(decisions) do
    "- design decisions a task cites: #{Enum.join(decisions, ", ")}. Answer `met` with the file and line that meets it, `scr` naming an accepted SCR of the change, or `departed`.\n"
  end

  defp field_lines([]), do: ""

  defp field_lines(fields) do
    "- tenant fields the diff adds or changes: #{Enum.join(fields, ", ")}. Answer `met` with the test file and line that refuses `nil` for it, or `missing`.\n"
  end

  @doc "The blocking findings the `checklist` answers leave over `subjects`."
  @spec findings(Path.t(), String.t(), subjects(), [map()]) :: [map()]
  def findings(worktree, change, subjects, checklist) do
    answers = Map.new(checklist, &{&1["subject"], &1})

    decision_findings(worktree, change, subjects.decisions, answers) ++
      for(
        field <- subjects.fields,
        not field_met?(answers[field]),
        do:
          finding("tenant field #{field}: #{state(answers[field])}; add a test that refuses nil")
      )
  end

  defp decision_findings(worktree, change, decisions, answers) do
    for id <- decisions,
        message = decision_problem(worktree, change, id, answers[id]),
        do: finding("design decision #{id}: #{message}")
  end

  defp decision_problem(_wt, _change, _id, %{"answer" => "met"}), do: nil

  defp decision_problem(_wt, _change, _id, %{"answer" => "departed"}),
    do: "departed; meet it or write an SCR"

  defp decision_problem(wt, change, _id, %{"answer" => "scr"} = a) do
    unless accepted_scr?(wt, change, a["evidence"]),
      do: "the SCR #{inspect(a["evidence"])} is not an accepted SCR of the change"
  end

  defp decision_problem(_wt, _change, _id, _none), do: "unanswered"

  defp field_met?(%{"answer" => "met"}), do: true
  defp field_met?(_other), do: false

  defp state(%{"answer" => "missing"}), do: "missing"
  defp state(_none), do: "unanswered"

  defp accepted_scr?(worktree, change, name) when is_binary(name) do
    base = name |> Path.basename() |> String.replace_suffix(".md", "")
    path = Path.join([worktree, "openspec", "changes", change, "scr", base <> ".md"])

    case File.read(path) do
      {:ok, text} -> Regex.match?(~r/^Status:[ \t]*accepted[ \t]*$/m, text)
      {:error, _} -> false
    end
  end

  defp accepted_scr?(_worktree, _change, _name), do: false

  defp decisions(worktree, change) do
    path = Path.join([worktree, "openspec", "changes", change, "tasks.md"])

    case File.read(path) do
      {:ok, text} -> ~r/\bD\d+\b/ |> Regex.scan(text) |> List.flatten() |> Enum.uniq()
      {:error, _} -> []
    end
  end

  defp fields(worktree, diff) do
    names = Keyword.get(Gatehouse.OpenSpec.settings(worktree), :tenant_fields) || @default_fields

    added =
      for "+" <> line = full <- String.split(diff, "\n"),
          not String.starts_with?(full, "+++"),
          do: line

    for name <- names,
        Enum.any?(added, &Regex.match?(~r/\b#{Regex.escape(name)}\b/, &1)),
        do: name
  end

  defp finding(message),
    do: %{step: "review", file: nil, line: nil, message: message, fix: nil, blocking: true}
end
