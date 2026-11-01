if Mix.env() == :test do
  defmodule Lagrange.Hosting.Suite.DatabaseSweeper do
    @moduledoc """
    Drops the `sandbox_*` databases and roles earlier runs left behind
    (`testing/FR-922`): they are committed DDL, so a run interrupted between
    creating and destroying one leaks it.

    The sweep is cluster-wide, so it never runs under a partition or on the shared
    server, where those names belong to other runs. A run is on the shared server
    when `LAGRANGE_TEST_SHARED_SERVER=1`, or when it names no server and
    `LAGRANGE_TEST_FRESH_SERVER` gives it none of its own, as
    `LagrangeTestKit.Database.open/3` decides.
    """

    require Logger

    alias Lagrange.Hosting.DataStore

    @doc """
    Drops every leaked sandbox database and role and returns the number of names
    dropped. Answers `0` where it may not sweep or cannot reach the maintenance
    role: a suite must not fail over its hygiene.
    """
    @spec sweep() :: non_neg_integer()
    def sweep do
      if partition?() or shared_server?(), do: 0, else: drop_leaked()
    end

    defp partition?, do: Lagrange.Env.get("MIX_TEST_PARTITION") not in [nil, ""]

    defp shared_server? do
      Lagrange.Env.get("LAGRANGE_TEST_SHARED_SERVER") == "1" or
        not (is_binary(Lagrange.Env.get("DATABASE_URL")) or
               is_binary(Lagrange.Env.get("LAGRANGE_DB_HOST")) or
               Lagrange.Env.get("LAGRANGE_TEST_FRESH_SERVER") == "1")
    end

    defp drop_leaked do
      case inventory() do
        {:ok, %{databases: databases, roles: roles}} ->
          Enum.count(Enum.uniq(databases ++ roles), &drop/1)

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
