defmodule Lagrange.Hosting.DataStore.Rewind do
  @moduledoc """
  The database half of a table rewind (`hosting/FR-1957`): restore a dump into
  a scratch database, read the named tables from it and from the live store,
  put the snapshot's rows back in one transaction, and say what changed.

  Reached through `Lagrange.Hosting.StoreSnapshots.rewind/2`, which holds the
  ledger order. The scratch database is dropped whatever happened.
  """

  alias Lagrange.Hosting.DataStore

  @primary_key """
  SELECT a.attname FROM pg_index i
  JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
  WHERE i.indrelid = to_regclass('public.' || quote_ident($1)) AND i.indisprimary
  ORDER BY array_position(i.indkey::int2[], a.attnum)
  """

  @doc "Each of `tables` with its primary key columns, or the first table that has none."
  @spec primary_keys(DataStore.Dump.store(), [String.t()]) ::
          {:ok, [{String.t(), [String.t()]}]} | {:error, term()}
  def primary_keys(store, tables) do
    with_store(store, fn conn ->
      Enum.reduce_while(tables, {:ok, []}, fn table, {:ok, acc} ->
        with :ok <- plain_table(table),
             {:ok, %{rows: [_ | _] = rows}} <- Postgrex.query(conn, @primary_key, [table]) do
          {:cont, {:ok, acc ++ [{table, List.flatten(rows)}]}}
        else
          {:ok, %{rows: []}} -> {:halt, {:error, {:no_primary_key, table}}}
          error -> {:halt, error}
        end
      end)
    end)
  end

  defp plain_table(table) do
    if table =~ ~r/^[a-z_][a-z0-9_]{0,62}$/,
      do: :ok,
      else: {:error, {:invalid_table, table}}
  end

  @doc """
  Puts the `keys` tables of `store` back to the dump at `path`, restored into
  the scratch database named for `snapshot_id`. Returns every row that differed.
  """
  @spec run(DataStore.Dump.store(), String.t(), map(), String.t(), [{String.t(), [String.t()]}]) ::
          {:ok, [map()]} | {:error, term()}
  def run(store, path, expected, snapshot_id, keys) do
    scratch = DataStore.scratch_name(store.database, snapshot_id)

    try do
      with :ok <- DataStore.create_scratch(scratch, store.role),
           :ok <- DataStore.restore(%{store | database: scratch}, path, expected),
           {:ok, snapshot} <- with_store(%{store | database: scratch}, &read_tables(&1, keys)),
           {:ok, now} <- with_store(store, &read_tables(&1, keys)),
           :ok <- with_store(store, &put_back(&1, keys, snapshot)) do
        {:ok, Enum.flat_map(keys, fn {table, _} -> diff(table, snapshot[table], now[table]) end)}
      end
    after
      _ = DataStore.drop_scratch(scratch)
    end
  end

  defp read_tables(conn, keys) do
    Enum.reduce_while(keys, {:ok, %{}}, fn {table, key}, {:ok, acc} ->
      statement = ~s[SELECT row_to_json(t)::text FROM "public"."#{table}" t]

      case Postgrex.query(conn, statement, []) do
        {:ok, %{rows: rows}} ->
          by_key =
            Map.new(rows, fn [json] ->
              row = Jason.decode!(json)
              {Map.take(row, key), row}
            end)

          {:cont, {:ok, Map.put(acc, table, by_key)}}

        error ->
          {:halt, error}
      end
    end)
  end

  defp put_back(conn, keys, snapshot) do
    tables = Enum.map_join(keys, ", ", fn {table, _} -> ~s("public"."#{table}") end)

    Postgrex.transaction(conn, fn tx ->
      with {:ok, _} <- Postgrex.query(tx, "TRUNCATE #{tables}", []),
           :ok <- insert_all(tx, keys, snapshot) do
        :ok
      else
        {:error, error} -> Postgrex.rollback(tx, error)
      end
    end)
    |> case do
      {:ok, :ok} -> :ok
      {:error, error} -> {:error, {:rewind_failed, describe(error)}}
    end
  end

  defp insert_all(tx, keys, snapshot) do
    Enum.reduce_while(keys, :ok, fn {table, _key}, :ok ->
      rows = Map.values(snapshot[table])
      name = ~s("public"."#{table}")

      statement =
        "INSERT INTO #{name} OVERRIDING SYSTEM VALUE " <>
          "SELECT * FROM json_populate_recordset(NULL::#{name}, $1::json)"

      case rows != [] and Postgrex.query(tx, statement, [rows]) do
        false -> {:cont, :ok}
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp diff(table, snapshot, now) do
    for key <- Enum.sort(Enum.uniq(Map.keys(snapshot) ++ Map.keys(now))),
        snapshot[key] != now[key] do
      {before, later} = {snapshot[key], now[key]}

      op =
        cond do
          before == nil -> :insert
          later == nil -> :delete
          true -> :update
        end

      %{table: table, op: op, key: key, before: before, after: later}
    end
  end

  defp with_store(store, fun) do
    case DataStore.connect_as(store.role, store.secret, store.database) do
      {:ok, conn} ->
        try do
          fun.(conn)
        after
          DataStore.close(conn)
        end

      {:error, error} ->
        {:error, {:unreachable, describe(error)}}
    end
  end

  defp describe(%{__exception__: true} = error), do: Exception.message(error)
  defp describe(other), do: inspect(other)
end
