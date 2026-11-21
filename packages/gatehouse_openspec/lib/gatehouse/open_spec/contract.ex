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

  # A process keeps what it parsed, keyed by the text's digest: one read of the
  # roadmap or the watch's rows parses each contract many times, and the YAML
  # parser takes about 3 ms a kilobyte. The cache is dropped once it holds
  # @cache_size texts, so a long-lived process stays bounded.
  @cache {__MODULE__, :parsed}
  @cache_size 512

  @doc """
  The contract in `text`, or `{:error, problems}`, each naming the key or
  entry. The same text parses once per process.
  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, [String.t()]}
  def parse(text) do
    case yaml(text) do
      {:ok, map} when is_map(map) -> scenarios(map)
      {:ok, nil} -> scenarios(%{})
      {:ok, other} -> {:error, ["holds #{inspect(other)}, not a mapping of keys"]}
      {:error, %{message: message}} -> {:error, ["does not parse as YAML: #{message}"]}
      {:error, other} -> {:error, ["does not parse as YAML: #{inspect(other)}"]}
    end
  end

  @doc """
  The YAML document in `text` as `YamlElixir.read_from_string/1` returns it,
  read once per process for the same text.
  """
  @spec yaml(String.t()) :: {:ok, term()} | {:error, term()}
  def yaml(text) do
    key = :crypto.hash(:sha256, text)
    cache = Process.get(@cache, %{})

    case cache do
      %{^key => read} ->
        read

      _ ->
        read = YamlElixir.read_from_string(text)
        cache = if map_size(cache) >= @cache_size, do: %{}, else: cache
        Process.put(@cache, Map.put(cache, key, read))
        read
    end
  end

  @doc """
  The contract whose keys a parse of it returned, as `parse/1` returns it,
  without reading YAML again.
  """
  @spec from_keys(map()) :: {:ok, t()} | {:error, [String.t()]}
  def from_keys(keys) when is_map(keys), do: scenarios(keys)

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
