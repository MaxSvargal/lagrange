defmodule Mix.Tasks.Gatehouse.Stores do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Lists every store an agent or a tool writes; --check fails on an unregistered one"
  @moduledoc """
  Prints the register of `Gatehouse.Store` (`coding-loop/FR-705`). `--check`
  exits non-zero naming a package module that writes a path no row
  matches, two rows claiming one path, a `local` or `telemetry` path git
  tracks, a `duplicate_of:` naming no store, or a new `local` path outside
  the roots; it prints each duplicate and `legacy-path` row as a warning.

      mix gatehouse.stores [--check] [--json]
  """

  use Mix.Task

  alias Gatehouse.Store

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [check: :boolean, json: :boolean])
    root = Gatehouse.Config.root()

    rows =
      case Store.rows(root) do
        {:ok, rows} -> rows
        {:error, duplicates} -> Mix.raise("stores:\n" <> Enum.join(duplicates, "\n"))
      end

    cond do
      opts[:check] ->
        Enum.each(Store.warnings(rows), &Mix.shell().info("warning: " <> &1))

        case Store.check(root, rows) do
          [] -> Mix.shell().info("stores: #{length(rows)} rows; every writer is registered")
          failures -> Mix.raise("stores:\n" <> Enum.join(failures, "\n"))
        end

      opts[:json] ->
        rows
        |> Enum.map(
          &(&1
            |> Map.take([:contributor, :identity | Store.fields()])
            |> Map.update!(:identity, fn i -> Map.new(i) end))
        )
        |> JSON.encode!()
        |> IO.puts()

      true ->
        IO.write(Store.render(rows))
    end
  end
end
