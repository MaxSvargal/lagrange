defmodule Gatehouse.OpenSpec.Guards do
  @moduledoc """
  The guard requirements listed in `openspec/guards.txt`, one id per line
  (`verification/FR-1188`). `touched/2` returns the listed ids a change's
  spec delta modifies or removes, matched by whole id; a requirement the
  delta only adds is not touched.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Ids, Tree}

  @file_path "openspec/guards.txt"

  @doc "The ids in `openspec/guards.txt` under `root`; `[]` when the file is absent."
  @spec ids(Path.t()) :: [String.t()]
  def ids(root) do
    case File.read(Path.join(root, @file_path)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            do: line

      {:error, _} ->
        []
    end
  end

  @doc "The listed ids `change`'s delta modifies or removes, sorted."
  @spec touched(Path.t(), Tree.change()) :: [String.t()]
  def touched(root, change) do
    guards = MapSet.new(ids(root))

    change.deltas
    |> Enum.flat_map(fn {_capability, _path, body} -> Ids.modified_ids(body) end)
    |> Enum.filter(&MapSet.member?(guards, &1))
    |> Enum.uniq()
    |> Enum.sort()
  end
end
