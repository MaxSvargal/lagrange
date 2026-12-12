defmodule Gatehouse.DebtMarkers do
  @moduledoc """
  A debt marker the work adds needs its annotation (`testing/FR-1440`): a
  `TODO`, `FIXME`, `XXX` or `HACK` comment, a skip tag or a check exclusion
  on a line added since `HEAD` to an `.ex` or `.exs` file, or in an
  untracked one, fails unless its line or the line above holds
  `debt: CLOSING YYYY-MM-DD` (`Gatehouse.DebtMarkers.Annotation`) naming an
  open change under `openspec/changes/` or a `@handle`, and a date after
  today. A marker counts only where its line starts with it.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check
  @behaviour Gatehouse.SourceRules

  alias Gatehouse.DebtMarkers.Annotation
  alias Gatehouse.Finding

  @markers [
    todo: ~r/^\s*#\s*(?:TODO|FIXME|XXX|HACK)\b:?(.*)$/,
    skip: ~r/^\s*@(?:tag|moduletag|describetag)\s+(?::skip\b|skip:)(.*)$/,
    exclusion: ~r/^\s*((?:#\s*(?:sobelow_skip|credo:disable-for-)|@dialyzer\s+\{:nowarn).*)$/
  ]
  @fix "add `debt: CLOSING YYYY-MM-DD` in a comment on its line or the line above, CLOSING an open change or a @handle"

  @impl Gatehouse.Check
  def blocking?, do: true

  @impl Gatehouse.Check
  def findings(root), do: findings(root, Gatehouse.Warns.today())

  @impl Gatehouse.SourceRules
  def rules do
    [
      %{
        name: "debt_markers",
        check: fn root ->
          for f <- findings(root), do: %{file: f.file, line: f.line, message: f.message}
        end
      }
    ]
  end

  @doc false
  @spec findings(Path.t(), Date.t()) :: [Finding.t()]
  def findings(root, today) do
    for {file, added} <- Gatehouse.ChangedFiles.added_lines(root, ["*.ex", "*.exs"]),
        {:ok, text} <- [File.read(Path.join(root, file))],
        lines = String.split(text, "\n"),
        {line, n} <- Enum.with_index(lines, 1),
        added == :all or n in added,
        {origin, _what} <- [marker(line)],
        problem <- [problem(root, Annotation.at(lines, n), today)],
        problem != nil do
      %Finding{
        rule: "debt_markers",
        file: file,
        line: n,
        blocking: true,
        message: "the #{origin} marker #{problem}: #{@fix} (testing/FR-1440)"
      }
    end
  end

  @doc "The origin (`:todo`, `:skip` or `:exclusion`) and text of the marker `line` starts with, or nil."
  @spec marker(String.t()) :: {atom(), String.t()} | nil
  def marker(line) do
    Enum.find_value(@markers, fn {origin, regex} ->
      case Regex.run(regex, line, capture: :all_but_first) do
        [what] -> {origin, strip(what)}
        nil -> nil
      end
    end)
  end

  defp strip(text),
    do: text |> String.replace(~r/\s*\bdebt:\s+\S+\s+\S+.*$/, "") |> String.trim()

  defp problem(_root, nil, _today), do: "has no debt annotation"

  defp problem(root, %{closing: closing, until: until, date: date}, today) do
    cond do
      not closing?(root, closing) ->
        "names `#{closing}`, which is neither an open change under openspec/changes/ nor a @handle"

      date == nil ->
        "ends on `#{until}`, which is not a date"

      Date.compare(date, today) != :gt ->
        "ends on #{until}, which is not after today (#{today})"

      true ->
        nil
    end
  end

  defp closing?(_root, "@" <> handle), do: handle != ""

  defp closing?(root, change) do
    change =~ ~r/\A[a-z0-9][a-z0-9-]*\z/ and change != "archive" and
      File.dir?(Path.join([root, "openspec", "changes", change]))
  end
end
