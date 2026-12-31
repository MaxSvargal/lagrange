defmodule Gatehouse.OpenSpec.Metadata do
  @moduledoc """
  A change's `.openspec.yaml` (`verification/FR-1024`): `parse/1` reads it
  with a YAML parser, so a block list reads as a list; `put/3` sets one
  top-level key and leaves every other line of the text as it was, which a
  dump of the parsed map would not (it drops comments and reorders keys).
  `hold_by: owner` reads as `person` for every reader (`verification/FR-1271`).
  """
  @moduledoc tier: :internal

  @type t :: %{optional(String.t()) => term()}

  @doc "The keys of a `.openspec.yaml` body, or `{:error, reason}` when it is no YAML mapping."
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(text) do
    case Gatehouse.OpenSpec.Contract.yaml(text) do
      {:ok, %{"hold_by" => "owner"} = map} -> {:ok, %{map | "hold_by" => "person"}}
      {:ok, map} when is_map(map) -> {:ok, map}
      {:ok, nil} -> {:ok, %{}}
      {:ok, other} -> {:error, "holds #{inspect(other)}, not a mapping of keys"}
      {:error, %{message: message}} -> {:error, message}
      {:error, other} -> {:error, inspect(other)}
    end
  end

  @doc "The text of `key`'s scalar value in `metadata`, or `nil`."
  @spec text(t(), String.t()) :: String.t() | nil
  def text(metadata, key) do
    case Map.get(metadata, key) do
      value when is_binary(value) -> String.trim(value)
      value when is_number(value) or is_boolean(value) -> to_string(value)
      _ -> nil
    end
  end

  @doc "`key`'s value in `metadata` as a list of names: a list, one scalar, or `[]`."
  @spec names(t(), String.t()) :: [String.t()]
  def names(metadata, key) do
    case Map.get(metadata, key) do
      nil -> []
      list when is_list(list) -> for item <- list, item != nil, do: to_string(item)
      value when is_map(value) -> []
      value -> [to_string(value)]
    end
  end

  @doc """
  The `gate_incident:` entries of change `change` (`verification/FR-1175`),
  each a `step:` and a `log:`, or `{:error, reason}` naming the change and
  the key.
  """
  @spec gate_incidents(t(), String.t()) ::
          {:ok, [%{step: String.t(), log: String.t()}]} | {:error, String.t()}
  def gate_incidents(metadata, change) do
    case Map.get(metadata, "gate_incident") do
      nil ->
        {:ok, []}

      entries when is_list(entries) ->
        case Enum.find(entries, &(incident(&1) == :error)) do
          nil ->
            {:ok, Enum.map(entries, &(&1 |> incident() |> elem(1)))}

          entry ->
            {:error, "#{change}: `gate_incident:` entry #{inspect(entry)} #{missing(entry)}"}
        end

      other ->
        {:error,
         "#{change}: `gate_incident:` holds #{inspect(other)}, not a list of `step:` and `log:` entries"}
    end
  end

  defp incident(%{"step" => step, "log" => log})
       when is_binary(step) and step != "" and is_binary(log) and log != "",
       do: {:ok, %{step: step, log: log}}

  defp incident(_entry), do: :error

  defp missing(entry) when is_map(entry) do
    case for key <- ~w(step log), not is_binary(entry[key]) or entry[key] == "", do: "`#{key}:`" do
      [] -> "is malformed"
      keys -> "is missing " <> Enum.join(keys, " and ")
    end
  end

  defp missing(_entry), do: "is no mapping of `step:` and `log:`"

  @doc """
  `text` with the top-level `key` set to `value`: its line, and the
  indented or `- ` lines under it, replaced in place, or a line appended
  when the key is absent. Every other line is left byte for byte.
  """
  @spec put(String.t(), String.t(), term()) :: String.t()
  def put(text, key, value) do
    lines = String.split(text, "\n")
    line = "#{key}: #{render(value)}"

    case Enum.find_index(lines, &key_line?(&1, key)) do
      nil ->
        body = String.trim_trailing(text, "\n")
        if body == "", do: line <> "\n", else: body <> "\n" <> line <> "\n"

      at ->
        {before, [_ | rest]} = Enum.split(lines, at)
        rest = Enum.drop_while(rest, &continuation?/1)
        Enum.join(before ++ [line | rest], "\n")
    end
  end

  @doc "Sets `key` to `value` in the file at `path`, as `put/3` does."
  @spec put!(Path.t(), String.t(), term()) :: :ok
  def put!(path, key, value), do: File.write!(path, put(File.read!(path), key, value))

  defp key_line?(line, key), do: String.starts_with?(line, key <> ":")

  defp continuation?(line), do: String.starts_with?(line, [" ", "\t", "-"])

  defp render(list) when is_list(list), do: "[" <> Enum.map_join(list, ", ", &render/1) <> "]"
  defp render(value) when is_boolean(value) or is_number(value), do: to_string(value)

  defp render(value) when is_binary(value) do
    if Regex.match?(~r/\A[A-Za-z][A-Za-z0-9_.\/-]*\z/, value) and
         value not in ~w(true false null yes no on off),
       do: value,
       else: inspect(value)
  end
end
