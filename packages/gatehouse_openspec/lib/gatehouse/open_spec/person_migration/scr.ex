defmodule Gatehouse.OpenSpec.PersonMigration.Scr do
  @moduledoc """
  An SCR's old status brought to one of the four words with its decision
  section (`verification/FR-1122`). The `Status:` paragraph, its line and
  the lines wrapped under it, folds into one line; `By:` and `Date:` come
  from the text, never from the clock or the file.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.ScrStatus

  @by_date ~r/\(([^(),]+),\s*(\d{4}-\d{2}-\d{2})\)/
  @status_by ~r/^\w+\s+by\s+(.+?),\s*(\d{4}-\d{2}-\d{2})/

  @doc """
  `{new_text, old_status, new_status, needs_person?}` for an SCR's text,
  or `:keep` when it holds one of the four words or a value the migration
  does not map. `needs_person?` is true when the decision names no `By:`
  or no `Date:`.
  """
  @spec migrate(String.t(), %{String.t() => String.t()}) ::
          {String.t(), String.t(), String.t(), boolean()} | :keep
  def migrate(text, statuses) do
    decision_line = line(text, ~r/^Decision:[ \t]*(.+)$/m)
    section = section_body(text)

    case ScrStatus.status(text, statuses) do
      {:ok, _word} ->
        :keep

      :many ->
        :keep

      :missing when decision_line == nil and section == nil ->
        {ScrStatus.put_status(text, "proposed"), "none", "proposed", false}

      :missing ->
        decide(text, "", decision_line, section)

      {:unknown, value} ->
        if target(value, decision_line || section),
          do: decide(text, value, decision_line, section),
          else: :keep
    end
  end

  defp target(value, decision) do
    word = value |> String.downcase() |> String.split(~r/[\s,.;:]/, parts: 2) |> hd()

    cond do
      word in ["decided", ""] and decision != nil and
          decision =~ ~r/\A(decided[^:]*:\s*)?rejected/i ->
        "rejected"

      word in ["decided", "", "applied", "accepted"] ->
        "accepted"

      word in ["withdrawn", "rejected"] ->
        "rejected"

      true ->
        nil
    end
  end

  defp decide(text, value, decision_line, section) do
    to = target(value, decision_line || section)
    {paragraph, rest} = status_paragraph(text)

    {by, date} =
      case Regex.run(@by_date, decision_line || "") || Regex.run(@by_date, section || "") do
        [_, who, day] ->
          {String.trim(who), day}

        nil ->
          case Regex.run(@status_by, value) do
            [_, who, day] -> {String.trim(who), day}
            nil -> {nil, first_date([value, decision_line, section])}
          end
      end

    rationale =
      [
        section,
        decision_line && clean_decision(decision_line),
        value != "" && free_text(paragraph)
      ]
      |> Enum.find(&(is_binary(&1) and String.trim(&1) != ""))
      |> Kernel.||("")
      |> String.trim()

    body =
      Enum.map_join([{"By", by}, {"Date", date}, {"Rationale", rationale}], fn {key, value} ->
        String.trim_trailing("#{key}: #{value}") <> "\n"
      end)

    new =
      rest
      |> String.replace(~r/^Decision:[ \t]*.+\n/m, "", global: false)
      |> put_section(body)
      |> ScrStatus.put_status(to)

    {new, if(value == "", do: "none", else: value |> String.split("\n") |> hd()), to,
     by == nil or date == nil}
  end

  defp first_date(texts) do
    Enum.find_value(texts, fn
      nil -> nil
      text -> line(text, ~r/(\d{4}-\d{2}-\d{2})/)
    end)
  end

  defp clean_decision(decision_line) do
    decision_line
    |> String.replace(@by_date, "")
    |> String.replace(~r/;?\s*see\s+`?## Decision`?\.?/, "")
    |> String.trim()
    |> String.trim_trailing(";")
  end

  defp free_text(paragraph),
    do: paragraph |> String.replace(~r/^Status:[ \t]*/, "") |> String.trim()

  defp status_paragraph(text) do
    case Regex.run(~r/^Status:[^\n]*(?:\n(?![A-Z][A-Za-z-]*:)[^\n#][^\n]*)*/m, text) do
      [paragraph] ->
        {paragraph, String.replace(text, paragraph, "Status: x", global: false)}

      nil ->
        {"", text}
    end
  end

  defp section_body(text) do
    case Regex.run(~r/^## Decision[ \t]*\n(.*?)(?=^## |\z)/ms, text) do
      [_, body] -> if String.trim(body) == "", do: nil, else: String.trim(body)
      nil -> nil
    end
  end

  defp put_section(text, body) do
    if Regex.match?(~r/^## Decision[ \t]*$/m, text) do
      Regex.replace(
        ~r/^## Decision[ \t]*\n.*?(?=^## |\z)/ms,
        text,
        fn _ -> "## Decision\n\n" <> body <> "\n" end,
        global: false
      )
      |> String.trim_trailing()
      |> Kernel.<>("\n")
    else
      String.trim_trailing(text) <> "\n\n## Decision\n\n" <> body
    end
  end

  defp line(text, regex) do
    case Regex.run(regex, text) do
      [_, value | _] -> String.trim(value)
      _ -> nil
    end
  end
end
