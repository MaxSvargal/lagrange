defmodule Gatehouse.OpenSpec.AshSync.Region do
  @moduledoc """
  The checksum line and the fact and escape-hatch tables of an `ash-derived`
  region (`verification/FR-1222`).
  """
  @moduledoc tier: :internal

  @checksum ~r/\A<!-- sha256:([0-9a-f]{64}) -->\n/
  @fact_row ~r/^\| `(resource:[^`]+)` \| (\{.*\}) \|$/m

  @doc "`text` under a line that holds its checksum."
  @spec seal(String.t()) :: String.t()
  def seal(text), do: "<!-- sha256:#{hash(text)} -->\n" <> text

  @doc "Whether the region `text` states a checksum its own text does not have."
  @spec edited?(String.t()) :: boolean()
  def edited?(text) do
    case Regex.run(@checksum, text) do
      [line, stated] -> hash(String.replace_prefix(text, line, "")) != stated
      nil -> false
    end
  end

  @doc "The table of `facts`, one row per criterion id."
  @spec facts(%{String.t() => map()}) :: iodata()
  def facts(facts) do
    [
      "#### Facts\n\n| Id | Properties |\n|---|---|\n",
      for({id, fact} <- Enum.sort(facts), do: "| `#{id}` | #{cell(fact)} |\n"),
      "\n"
    ]
  end

  @doc "The table of `hatches`, one row per criterion id with its kinds."
  @spec hatches([%{at: String.t(), kind: String.t()}]) :: iodata()
  def hatches([]), do: []

  def hatches(hatches) do
    rows =
      for {at, kinds} <- hatches |> Enum.group_by(& &1.at, & &1.kind) |> Enum.sort(),
          do: "| `#{at}` | #{kinds |> Enum.uniq() |> Enum.join(", ")} |\n"

    ["#### Escape hatches\n\n| Id | Kinds |\n|---|---|\n", rows, "\n"]
  end

  @doc "The facts the fact rows of `text` hold."
  @spec parse(String.t()) :: %{String.t() => map()}
  def parse(text) do
    for [_row, id, cell] <- Regex.scan(@fact_row, text),
        into: %{},
        do: {id, cell |> String.replace("\\|", "|") |> JSON.decode!()}
  end

  defp cell(fact),
    do: fact |> :json.encode(&encode/2) |> IO.iodata_to_binary() |> String.replace("|", "\\|")

  defp encode(nil, _encode), do: "null"
  defp encode(%{} = map, encode), do: map |> Enum.sort() |> :json.encode_key_value_list(encode)
  defp encode(value, encode), do: :json.encode_value(value, encode)

  defp hash(text), do: :sha256 |> :crypto.hash(text) |> Base.encode16(case: :lower)
end
