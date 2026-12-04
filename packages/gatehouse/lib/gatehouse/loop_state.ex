defmodule Gatehouse.LoopState do
  @moduledoc """
  Whether a tree differs from another only in loop state
  (`coding-loop/FR-791`): the `.openspec.yaml` of open changes, and in each
  only the keys `priority`, `hold` and `hold_by`.
  """
  @moduledoc tier: :internal

  @keys ~w(priority hold hold_by)
  @meta ~r{\Aopenspec/changes/(?!archive/)([^/]+)/\.openspec\.yaml\z}

  @type change :: {String.t(), [String.t()]}

  @doc """
  `{:ok, changes}`, each change with the loop-state keys `to` changes in
  it, when `to` differs from `from` only in loop state; `{:error, text}`
  naming a metadata file of `to` that does not parse; else `false`.
  """
  @spec only?(Path.t(), String.t(), String.t()) ::
          {:ok, [change()]} | {:error, String.t()} | false
  def only?(root, from, to) do
    case metadata_paths(root, from, to) do
      {:ok, [_ | _] = paths} -> changes(root, from, to, paths)
      _ -> false
    end
  end

  defp changes(root, from, to, paths) do
    paths
    |> Enum.reduce_while([], fn {change, path}, acc ->
      case keys(root, from, to, path) do
        {:ok, keys} -> {:cont, [{change, keys} | acc]}
        other -> {:halt, other}
      end
    end)
    |> case do
      changes when is_list(changes) -> {:ok, Enum.reverse(changes)}
      other -> other
    end
  end

  @doc "The text of `changes` in a verdict reason: `priority of c1, hold and hold_by of c2`."
  @spec describe([change()]) :: String.t()
  def describe(changes),
    do:
      Enum.map_join(changes, ", ", fn {change, keys} ->
        "#{Enum.join(keys, " and ")} of #{change}"
      end)

  defp metadata_paths(root, from, to) do
    case git(root, ["diff-tree", "-r", "-z", "--no-renames", "--name-status", from, to]) do
      {out, 0} ->
        out
        |> String.split(<<0>>, trim: true)
        |> Enum.chunk_every(2)
        |> Enum.reduce_while({:ok, []}, fn
          ["M", path], {:ok, acc} ->
            case Regex.run(@meta, path) do
              [_, change] -> {:cont, {:ok, [{change, path} | acc]}}
              nil -> {:halt, false}
            end

          _other, _acc ->
            {:halt, false}
        end)
        |> case do
          {:ok, paths} -> {:ok, Enum.reverse(paths)}
          false -> false
        end

      _ ->
        false
    end
  end

  defp keys(root, from, to, path) do
    with {:ok, old} <- read(root, from, path),
         {:ok, old} <- parse(old),
         {:ok, new} <- read(root, to, path) do
      case parse(new) do
        {:ok, new} -> compare(old, new)
        {:error, reason} -> {:error, "#{path} does not parse: #{reason}"}
      end
    else
      _ -> false
    end
  end

  defp parse(text) do
    case YamlElixir.read_from_string(text) do
      {:ok, map} when is_map(map) -> {:ok, map}
      {:ok, nil} -> {:ok, %{}}
      {:ok, other} -> {:error, "holds #{inspect(other)}, not a mapping of keys"}
      {:error, %{message: message}} -> {:error, message}
      {:error, other} -> {:error, inspect(other)}
    end
  end

  defp compare(old, new) do
    changed = for key <- @keys, Map.fetch(old, key) != Map.fetch(new, key), do: key

    if changed != [] and Map.drop(old, @keys) == Map.drop(new, @keys),
      do: {:ok, changed},
      else: false
  end

  defp read(root, tree, path) do
    case git(root, ["cat-file", "blob", "#{tree}:#{path}"]) do
      {text, 0} -> {:ok, text}
      _ -> :error
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
