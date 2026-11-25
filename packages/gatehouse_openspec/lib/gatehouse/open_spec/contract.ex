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

  @parsed {__MODULE__, :parsed}
  @kept 512

  @doc """
  The contract in `text`, or `{:error, problems}`, each naming the key or
  entry. The YAML is read through `yaml/1`, so a process parses one text once.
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
  The YAML of contract `text` as `YamlElixir.read_from_string/1` gives it.
  A contract text is parsed once (`coding-loop/FR-666`): a process keeps
  each result by the text's digest, up to #{@kept} texts, since one read of
  a change tree asks for a contract once per caller and per dependent; and a
  text that parses is also kept on disk, in `cache_dir/0`, for the next
  process, since RESHER's contracts take seconds to parse and most do not
  change between two `mix lagrange.loop status`.
  """
  @spec yaml(String.t()) :: {:ok, term()} | {:error, term()}
  def yaml(text) do
    digest = :erlang.md5(text)
    kept = Process.get(@parsed, %{})

    case kept do
      %{^digest => read} ->
        read

      _ ->
        read = stored(digest) || store(digest, YamlElixir.read_from_string(text))
        kept = if map_size(kept) >= @kept, do: %{}, else: kept
        Process.put(@parsed, Map.put(kept, digest, read))
        read
    end
  end

  @doc """
  Where parsed contracts are kept between processes: `GATEHOUSE_YAML_CACHE`,
  else the account's own cache folder, so two accounts sharing a checkout
  never write each other's files. `GATEHOUSE_YAML_CACHE=off` keeps none.
  """
  @spec cache_dir() :: Path.t() | nil
  def cache_dir do
    case Gatehouse.Config.env("GATEHOUSE_YAML_CACHE") do
      "off" -> nil
      dir when is_binary(dir) and dir != "" -> dir
      _ -> :filename.basedir(:user_cache, "gatehouse/contract-yaml")
    end
  end

  # Entries unread for this long go when a process first stores one.
  @stale_days 30

  # The parser's version is in the name: another version may read a text otherwise.
  defp entry(dir, digest) do
    vsn = Application.spec(:yaml_elixir, :vsn) || ~c"0"
    Path.join(dir, "#{Base.encode16(digest, case: :lower)}-#{vsn}.json")
  end

  defp stored(digest) do
    with dir when is_binary(dir) <- cache_dir(),
         path = entry(dir, digest),
         {:ok, bin} <- File.read(path),
         {:ok, _} = read <- JSON.decode(bin) do
      _ = File.touch(path)
      read
    else
      _ -> nil
    end
  end

  # JSON, not the term format: a file in the cache folder is never turned
  # into a term. Only a parse that reads back the same is kept.
  defp json({:ok, value}) do
    text = JSON.encode!(value)
    if JSON.decode(text) == {:ok, value}, do: text
  rescue
    _ in [Protocol.UndefinedError, ArgumentError] -> nil
  end

  defp store(digest, {:ok, _} = read) do
    with dir when is_binary(dir) <- cache_dir(),
         :ok <- File.mkdir_p(dir) do
      prune(dir)
      path = entry(dir, digest)
      tmp = path <> ".#{System.pid()}-#{System.unique_integer([:positive])}"

      with text when is_binary(text) <- json(read),
           :ok <- File.write(tmp, text),
           :ok <- File.rename(tmp, path) do
        :ok
      else
        _ -> File.rm(tmp)
      end
    end

    read
  end

  defp store(_digest, read), do: read

  defp prune(dir) do
    unless Process.get({__MODULE__, :pruned}) do
      Process.put({__MODULE__, :pruned}, true)
      cutoff = System.os_time(:second) - @stale_days * 86_400

      for name <- File.ls!(dir),
          path = Path.join(dir, name),
          {:ok, %{mtime: mtime}} <- [File.stat(path, time: :posix)],
          mtime < cutoff,
          do: File.rm(path)
    end
  rescue
    File.Error -> :ok
  end

  @doc "The contract whose keys `keys` holds, as `parse/1` gives it from their YAML."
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
