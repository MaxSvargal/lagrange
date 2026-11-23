defmodule Lagrange.Loop.State do
  @moduledoc """
  The classes of orchestration state (`coding-loop/FR-228`): the table in
  `priv/state_classes.tsv`, one row per kind with its class, lifetime,
  reader, home, schema and writer, and the check that every writer the
  loop or the orchestrator skill names has a row, that `run` state lives
  in the loop store, and that a view has only its renderer as writer.
  The table is the loop's contribution to `Gatehouse.Store`
  (`coding-loop/FR-705`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Store.LedgerRule

  @columns ~w(kind class lifetime reader home schema writer path merge identity duplicate_of legacy)a
  @store "loop store"

  @doc "The shipped table."
  @spec table() :: Path.t()
  def table, do: Application.app_dir(:lagrange_loop, "priv/state_classes.tsv")

  @doc "The orchestrator skill the check reads."
  @spec skill() :: Path.t()
  def skill,
    do:
      Application.app_dir(:gatehouse_openspec, "priv/claude_plugin/skills/lagrange-orchestrator")

  @doc "The classes of the store register."
  @spec classes() :: [String.t()]
  def classes, do: Gatehouse.Store.classes()

  @doc "The table's rows as `Gatehouse.Store` rows."
  @spec stores(Path.t()) :: [map()]
  def stores(path \\ table()) do
    for row <- rows(path),
        do: %{
          id: row.kind,
          path: row.path,
          class: row.class,
          schema: row.schema,
          writer: row.writer,
          readers: row.reader,
          retention: row.lifetime,
          merge: row.merge,
          identity: row.identity,
          duplicate_of: row.duplicate_of,
          legacy: row.legacy
        }
  end

  @doc "The rows of the table at `path`, as maps keyed by column."
  @spec rows(Path.t()) :: [%{atom() => String.t()}]
  def rows(path \\ table()) do
    [_header | lines] = path |> File.read!() |> String.split("\n", trim: true)

    for line <- lines do
      values = String.split(line, "\t")
      Map.new(Enum.zip(@columns, values ++ List.duplicate("", length(@columns))))
    end
  end

  @doc "The table as aligned text, one row per kind."
  @spec render([map()]) :: String.t()
  def render(rows) do
    lines = [
      Enum.map(@columns, &Atom.to_string/1)
      | Enum.map(rows, &Enum.map(@columns, fn c -> &1[c] end))
    ]

    widths =
      for i <- 0..(length(@columns) - 1),
          do: lines |> Enum.map(&String.length(Enum.at(&1, i))) |> Enum.max()

    Enum.map_join(lines, "\n", fn cells ->
      cells
      |> Enum.zip(widths)
      |> Enum.map_join("  ", fn {c, w} -> String.pad_trailing(c, w) end)
      |> String.trim_trailing()
    end) <> "\n"
  end

  @doc """
  The failures of `rows` against the writers the loop's ledger kinds and
  the skill files under `skill` name: a `ledger put KIND` or `view NAME`
  with no row, a row of an unknown class, a `run` kind whose home is not
  the loop store, and a `view` whose writer is not `view KIND`.
  """
  @spec check([map()], Path.t()) :: [String.t()]
  def check(rows, skill \\ skill()) do
    kinds = MapSet.new(rows, & &1.kind)

    missing =
      for {name, file} <- named(skill), name not in kinds, uniq: true do
        "writer #{name} named in #{file} has no row in state_classes.tsv"
      end

    missing ++ Enum.flat_map(rows, &row_failures/1)
  end

  defp row_failures(%{kind: kind, class: class} = row) do
    cond do
      class not in classes() ->
        ["#{kind}: class #{inspect(class)} is none of #{Enum.join(classes(), ", ")}"]

      class == "run" and row.home != @store ->
        ["#{kind}: run state has the home #{row.home}; run state lives in the #{@store}"]

      class == "view" and row.writer != "view #{kind}" ->
        ["#{kind}: a view is written by its renderer `view #{kind}`, not by #{row.writer}"]

      true ->
        []
    end
  end

  defp named(skill) do
    loop = for kind <- Map.keys(LedgerRule.states()), do: {kind, "Lagrange.Loop.Store.LedgerRule"}

    files =
      for file <- Path.wildcard(Path.join(skill, "**/*.md")),
          text = File.read!(file),
          [name] <-
            Regex.scan(~r/`(?:mix lagrange\.loop )?(?:ledger put|view) ([a-z][a-z-]*)\b/, text,
              capture: :all_but_first
            ),
          name not in ~w(KIND NAME),
          do: {name, Path.relative_to(file, skill)}

    loop ++ files
  end
end
