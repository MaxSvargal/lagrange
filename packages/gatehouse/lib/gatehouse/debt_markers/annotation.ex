defmodule Gatehouse.DebtMarkers.Annotation do
  @moduledoc """
  The `debt: CLOSING YYYY-MM-DD` comment a debt marker carries on its line
  or the line above (`testing/FR-1440`): CLOSING an open change or a
  `@handle`, the date the debt ends.
  """
  @moduledoc tier: :public

  @annotation ~r/#.*\bdebt:\s+(\S+)\s+(\S+)/

  @type t :: %{closing: String.t(), until: String.t(), date: Date.t() | nil}

  @doc "The annotation of line `n` (1-based) of `lines`, read on it or the line above, or nil."
  @spec at([String.t()], pos_integer()) :: t() | nil
  def at(lines, n) do
    parse(Enum.at(lines, n - 1, "")) || (n > 1 && parse(Enum.at(lines, n - 2))) || nil
  end

  defp parse(line) do
    case Regex.run(@annotation, line, capture: :all_but_first) do
      [closing, until] ->
        date =
          case Date.from_iso8601(until) do
            {:ok, date} -> date
            {:error, _} -> nil
          end

        %{closing: closing, until: until, date: date}

      nil ->
        nil
    end
  end

  @doc "`text` without its annotation."
  @spec strip(String.t()) :: String.t()
  def strip(text), do: text |> String.replace(~r/\s*\bdebt:\s+\S+\s+\S+.*$/, "") |> String.trim()
end
