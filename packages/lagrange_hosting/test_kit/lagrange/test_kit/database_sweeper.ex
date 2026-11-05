if Mix.env() == :test do
  defmodule Lagrange.Hosting.Suite.DatabaseSweeper do
    @moduledoc """
    Drops the `sandbox_*` databases and roles earlier runs of this worktree left behind
    (`testing/FR-922`): they are committed DDL, so a run interrupted between creating and
    destroying one leaks it.

    A name goes only if `Lagrange.Hosting.Suite.RunMark` holds it for a run that has
    exited, and only from the server `:sandbox_database` names. Every other sandbox on
    that server belongs to someone else, whichever server it is.
    """

    require Logger

    alias Lagrange.Hosting.DataStore
    alias Lagrange.Hosting.Suite.RunMark

    @doc """
    Drops every sandbox an exited run of this worktree left and returns the number of names
    dropped. Answers `0` where it cannot reach the maintenance role: a suite must not fail
    over its hygiene. A mark goes once nothing it names is left on the server.
    """
    @spec sweep() :: non_neg_integer()
    def sweep, do: sweep(marks: RunMark.dir(:database))

    @doc false
    @spec sweep(keyword()) :: non_neg_integer()
    def sweep(opts) do
      :ok = RunMark.attach()

      case RunMark.abandoned(Keyword.fetch!(opts, :marks)) do
        [] -> 0
        abandoned -> drop_leaked(abandoned)
      end
    end

    defp drop_leaked(abandoned) do
      case inventory() do
        {:ok, %{databases: databases, roles: roles}} ->
          held = MapSet.new(databases ++ roles)
          abandoned |> Enum.map(&settle(&1, held)) |> Enum.sum()

        {:error, reason} ->
          Logger.warning("could not sweep leaked sandbox databases: #{inspect(reason)}")
          0
      end
    end

    defp inventory do
      DataStore.inventory()
    rescue
      error in ArgumentError -> {:error, error}
    end

    defp settle({mark, names}, held) do
      leaked = Enum.filter(names, &(&1 in held))
      dropped = Enum.count(leaked, &drop/1)
      if dropped == length(leaked), do: File.rm(mark)
      dropped
    end

    defp drop(name) do
      case DataStore.drop_by_identifier(name) do
        :ok ->
          true

        {:error, reason} ->
          Logger.warning("could not drop leaked sandbox database #{name}: #{inspect(reason)}")
          false
      end
    end
  end
end
