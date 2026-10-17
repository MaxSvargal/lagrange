defmodule Axonn.Engine.HandWritten do
  @moduledoc """
  What the Coder wrote by hand, sorted by kind, and the kinds a batch of
  runs repeats (`agents/FR-366`).
  """

  import Ecto.Query

  @writers ~w(Write Edit MultiEdit NotebookEdit)

  @type kind :: :entity | :page_markup | :page_logic | :operations | :tests | :other
  @type report :: %{
          runs: non_neg_integer(),
          scaffold_only: non_neg_integer(),
          repeated: [%{kind: kind(), runs: [Ecto.UUID.t()], files: [String.t()]}]
        }

  @spec kind(String.t()) :: kind()
  def kind(path) do
    path = relative(path)

    cond do
      String.starts_with?(path, "test/") -> :tests
      String.ends_with?(path, ".heex") -> :page_markup
      path =~ ~r{^lib/[^/]+_web/(operations\.ex|forms/)} -> :operations
      path =~ ~r{^lib/[^/]+_web/.+\.ex$} -> :page_logic
      path =~ ~r{^lib/[^/]+/.+\.ex$} -> :entity
      true -> :other
    end
  end

  @doc "Each run's files the Coder wrote, with their kind; a run with none maps to `[]`."
  @spec edits([Ecto.UUID.t()]) :: %{Ecto.UUID.t() => [%{path: String.t(), kind: kind()}]}
  def edits(run_ids) do
    dumped = Enum.map(run_ids, &Ecto.UUID.dump!/1)

    rows =
      from(e in "engine_run_events",
        join: s in "engine_stages",
        on: s.id == e.stage_id,
        where:
          e.run_id in ^dumped and s.role == "coder" and e.kind == "tool_call" and
            fragment("?->>'name'", e.payload) in ^@writers,
        select: {e.run_id, fragment("?->'input'->>'file_path'", e.payload)}
      )
      |> Axonn.Resource.repo().all()

    written =
      rows
      |> Enum.reject(fn {_run, path} -> is_nil(path) end)
      |> Enum.group_by(fn {run, _path} -> Ecto.UUID.load!(run) end, fn {_run, path} ->
        relative(path)
      end)

    Map.new(run_ids, fn run ->
      paths = written |> Map.get(run, []) |> Enum.uniq() |> Enum.sort()
      {run, Enum.map(paths, &%{path: &1, kind: kind(&1)})}
    end)
  end

  @doc "The kinds written by hand in two or more of `run_ids`, with those runs and files."
  @spec report([Ecto.UUID.t()]) :: report()
  def report(run_ids) do
    edits = edits(run_ids)

    repeated =
      for {kind, entries} <- Enum.group_by(by_kind(edits), & &1.kind),
          runs = entries |> Enum.map(& &1.run) |> Enum.uniq(),
          length(runs) >= 2 do
        %{
          kind: kind,
          runs: runs,
          files: entries |> Enum.map(& &1.path) |> Enum.uniq() |> Enum.sort()
        }
      end

    %{
      runs: map_size(edits),
      scaffold_only: Enum.count(edits, fn {_run, files} -> files == [] end),
      repeated: Enum.sort_by(repeated, &(-length(&1.runs)))
    }
  end

  @doc "The runs with a Coder stage recorded in the last `days` days."
  @spec recent(pos_integer()) :: [Ecto.UUID.t()]
  def recent(days) do
    from(s in "engine_stages",
      where: s.role == "coder" and s.inserted_at > ago(^days, "day"),
      select: s.run_id,
      distinct: true
    )
    |> Axonn.Resource.repo().all()
    |> Enum.map(&Ecto.UUID.load!/1)
  end

  defp by_kind(edits) do
    for {run, files} <- edits, file <- files, do: Map.put(file, :run, run)
  end

  defp relative(path) do
    case Regex.run(~r{/workspaces/[^/]+/(.+)$}, path) do
      [_whole, inside] -> inside
      nil -> path
    end
  end
end
