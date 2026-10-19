defmodule Axonn.Platform.DataCase do
  @moduledoc """
  The data case of the package's tests: each test owns a sandbox connection
  on `Axonn.Platform.TestRepo` and the records `given:` names
  (`testing/FR-024`). A module tagged `:real_schemas` runs on real
  connections and sweeps what it committed.
  """

  use ExUnit.CaseTemplate

  alias Axonn.Platform.TestRepo

  using do
    quote do
      alias Axonn.Platform.TestRepo, as: Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Axonn.Platform.DataCase
    end
  end

  setup tags do
    Axonn.Platform.DataCase.setup_sandbox(tags)
    Axonn.TestKit.IdleDb.track(tags)
    {:ok, Axonn.TestKit.Context.build(tags)}
  end

  @doc "Starts the sandbox owner for a test, or opts a `:real_schemas` test out of it."
  def setup_sandbox(tags) do
    if tags[:real_schemas] do
      refuse_async!(tags)
      Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :auto)
      if !:persistent_term.get({__MODULE__, :swept?}, false), do: sweep!()

      on_exit(fn ->
        sweep!()
        Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)
      end)
    else
      pid = Ecto.Adapters.SQL.Sandbox.start_owner!(TestRepo, shared: not tags[:async])

      on_exit(fn ->
        unless tags[:async], do: Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)
        Ecto.Adapters.SQL.Sandbox.stop_owner(pid)
      end)
    end

    Axonn.TestKit.Owner.start(tags)
  end

  defp refuse_async!(tags) do
    if tags[:async] do
      raise "#{inspect(tags[:module])} is tagged `:real_schemas` and must be `async: false`: " <>
              "the tag puts the whole repo into `:auto` mode and truncates the shared tables."
    end
  end

  defp sweep! do
    case dirty_public_tables() do
      [] ->
        :ok

      tables ->
        list = Enum.map_join(tables, ", ", &~s("#{&1}"))
        Ecto.Adapters.SQL.query!(TestRepo, "TRUNCATE TABLE #{list} RESTART IDENTITY CASCADE", [])
    end

    :persistent_term.put({__MODULE__, :swept?}, true)
    refute_tenant_schemas!()
  end

  defp dirty_public_tables do
    {:ok, %{rows: rows}} =
      Ecto.Adapters.SQL.query(
        TestRepo,
        "SELECT tablename FROM pg_tables WHERE schemaname = 'public' " <>
          "AND tablename <> 'schema_migrations'",
        []
      )

    case Enum.map(rows, fn [table] -> table end) do
      [] ->
        []

      tables ->
        probe =
          Enum.map_join(tables, " UNION ALL ", fn table ->
            ~s|SELECT '#{table}' WHERE EXISTS (SELECT 1 FROM "#{table}")|
          end)

        {:ok, %{rows: dirty}} = Ecto.Adapters.SQL.query(TestRepo, probe, [])
        Enum.map(dirty, fn [table] -> table end)
    end
  end

  @doc "Fails the run if any `tenant_*` schema exists (`tenancy/FR-001`)."
  def refute_tenant_schemas! do
    {:ok, %{rows: rows}} =
      Ecto.Adapters.SQL.query(
        TestRepo,
        "SELECT nspname FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'",
        []
      )

    case rows do
      [] ->
        :ok

      rows ->
        raise "A `:real_schemas` test left tenant schema(s) behind: " <>
                Enum.map_join(rows, ", ", fn [schema] -> schema end)
    end
  end

  @doc "A helper that transforms changeset errors into a map of messages."
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
