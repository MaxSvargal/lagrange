defmodule Gatehouse.OpenSpec.Contract do
  @moduledoc """
  A change's contract, `contract.yaml` or a proposed one
  (`verification/FR-1033`), read with a YAML parser: a mapping whose
  `scenarios:` is a list of entries, each a mapping with an `id:` and a
  `test:`.
  """
  @moduledoc tier: :internal

  @type scenario :: %{id: String.t(), test: String.t(), app: String.t() | nil}
  @type t :: %{scenarios: [scenario()], keys: map()}

  @doc "The contract in `text`, or `{:error, problems}`, each naming the key or entry."
  @spec parse(String.t()) :: {:ok, t()} | {:error, [String.t()]}
  def parse(text) do
    case YamlElixir.read_from_string(text) do
      {:ok, map} when is_map(map) -> scenarios(map)
      {:ok, nil} -> scenarios(%{})
      {:ok, other} -> {:error, ["holds #{inspect(other)}, not a mapping of keys"]}
      {:error, %{message: message}} -> {:error, ["does not parse as YAML: #{message}"]}
      {:error, other} -> {:error, ["does not parse as YAML: #{inspect(other)}"]}
    end
  end

  defp scenarios(map) do
    case Map.get(map, "scenarios", []) do
      list when is_list(list) ->
        rows = list |> Enum.with_index(1) |> Enum.map(&entry/1)

        case for({:error, problem} <- rows, do: problem) do
          [] -> {:ok, %{scenarios: for({:ok, row} <- rows, do: row), keys: map}}
          problems -> {:error, problems}
        end

      nil ->
        {:ok, %{scenarios: [], keys: map}}

      other ->
        {:error, ["`scenarios:` holds #{inspect(other)}, not a list"]}
    end
  end

  defp entry({%{"id" => id, "test" => test} = row, _at}) when is_binary(id) and is_binary(test),
    do: {:ok, %{id: id, test: test, app: text(row["app"])}}

  defp entry({%{} = row, at}) do
    missing = for key <- ~w(id test), not is_binary(row[key]), do: "`#{key}:`"

    {:error,
     "scenarios entry #{at} (#{text(row["id"]) || "no id"}) has no #{Enum.join(missing, " or ")}"}
  end

  defp entry({other, at}),
    do: {:error, "scenarios entry #{at} is #{inspect(other)}, not a mapping"}

  defp text(nil), do: nil
  defp text(value), do: to_string(value)
end
