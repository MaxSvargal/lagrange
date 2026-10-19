defmodule Axonn.TestKit.DataCase do
  @moduledoc """
  The one data case core (`testing/FR-030`): the sandbox owner and the test's
  owner record (`testing/FR-029`), the `:real_schemas` two-connection mode and
  its truncate sweep, the idle-database count and the shares claim.

      use Axonn.TestKit.DataCase,
        repo: MyApp.Repo,
        keep_tables: ~w(seeded_catalog),
        prepare: {MyApp.DataCase, :bind_ports},
        bind: {MyApp.DataCase, :bind_fakes}

  `repo:` is required. `keep_tables:` survive the sweep beside
  `schema_migrations`. `prepare:` runs with the tags before the sandbox
  starts; `bind:` runs with the tags after it. The using module writes its
  own `using` block.
  """

  import ExUnit.Callbacks, only: [on_exit: 1]

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      use ExUnit.CaseTemplate

      @data_case Keyword.merge(
                   [core: Axonn.TestKit.DataCase, keep_tables: [], prepare: nil, bind: nil],
                   opts
                 )

      @doc false
      def __data_case__, do: @data_case

      setup_all tags do
        Axonn.TestKit.Shares.claim_tags(tags)
      end

      setup tags do
        setup_sandbox(tags)
        Axonn.TestKit.IdleDb.track(tags)
        Axonn.TestKit.DataCase.call(@data_case[:bind], tags)
        {:ok, Axonn.TestKit.Context.build(tags)}
      end

      @doc "Starts the sandbox and the owner for a test, or opts a `:real_schemas` test out of the sandbox."
      def setup_sandbox(tags), do: Axonn.TestKit.DataCase.setup_sandbox(tags, @data_case)

      @doc "Truncates every public table that holds a row, but the kept ones."
      def sweep!, do: Axonn.TestKit.DataCase.sweep!(@data_case)

      @doc "Fails the run if any `tenant_*` schema exists (`tenancy/FR-001`)."
      def refute_tenant_schemas!, do: Axonn.TestKit.DataCase.refute_tenant_schemas!(@data_case[:repo])

      @doc "Changeset errors as a map of messages."
      def errors_on(changeset), do: Axonn.TestKit.DataCase.errors_on(changeset)
    end
  end

  @doc false
  def call(nil, _tags), do: :ok
  def call({module, function}, tags), do: apply(module, function, [tags])

  @doc "The sandbox for one test under `config`, a using module's `__data_case__/0`."
  @spec setup_sandbox(map(), keyword()) :: :ok
  def setup_sandbox(tags, config) do
    repo = Keyword.fetch!(config, :repo)
    call(config[:prepare], tags)

    if tags[:real_schemas] do
      refuse_async!(tags)
      Ecto.Adapters.SQL.Sandbox.mode(repo, :auto)
      if !:persistent_term.get({__MODULE__, repo, :swept?}, false), do: sweep!(config)

      on_exit(fn ->
        sweep!(config)
        Ecto.Adapters.SQL.Sandbox.mode(repo, :manual)
      end)
    else
      pid = Ecto.Adapters.SQL.Sandbox.start_owner!(repo, shared: not tags[:async])

      on_exit(fn ->
        unless tags[:async], do: Ecto.Adapters.SQL.Sandbox.mode(repo, :manual)
        Ecto.Adapters.SQL.Sandbox.stop_owner(pid)
      end)
    end

    start_owner(tags)
  end

  @doc """
  Opens the test's owner record and closes it at exit, before an `on_exit`
  registered earlier, such as the one that retires the sandbox connection.
  """
  @spec start_owner(map()) :: :ok
  def start_owner(tags), do: Axonn.TestKit.Owner.start(tags)

  defp refuse_async!(tags) do
    if tags[:async] do
      raise """
      #{inspect(tags[:module])} is tagged `:real_schemas` and declared `async: true`.

      `:real_schemas` puts the whole repo into `:auto` mode and truncates the
      shared tables. Both are global, so while this module runs, every
      concurrently running test loses its sandbox isolation and its rows.

      Declare it `async: false`.
      """
    end
  end

  @doc "Truncates every public table of `config`'s repo that holds a row, but the kept ones."
  @spec sweep!(keyword()) :: :ok
  def sweep!(config) do
    repo = Keyword.fetch!(config, :repo)

    case dirty_public_tables(repo, Keyword.get(config, :keep_tables, [])) do
      [] -> :ok
      tables -> truncate_tables(repo, tables)
    end

    :persistent_term.put({__MODULE__, repo, :swept?}, true)
    refute_tenant_schemas!(repo)
  end

  defp dirty_public_tables(repo, keep) do
    {:ok, %{rows: rows}} =
      Ecto.Adapters.SQL.query(
        repo,
        "SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND NOT (tablename = ANY($1))",
        [["schema_migrations" | keep]]
      )

    case Enum.map(rows, fn [table] -> table end) do
      [] ->
        []

      tables ->
        probe =
          Enum.map_join(tables, " UNION ALL ", fn table ->
            ~s|SELECT '#{table}' WHERE EXISTS (SELECT 1 FROM "#{table}")|
          end)

        {:ok, %{rows: dirty}} = Ecto.Adapters.SQL.query(repo, probe, [])
        Enum.map(dirty, fn [table] -> table end)
    end
  end

  defp truncate_tables(repo, tables) do
    list = Enum.map_join(tables, ", ", &~s("#{&1}"))
    Ecto.Adapters.SQL.query!(repo, "TRUNCATE TABLE #{list} RESTART IDENTITY CASCADE", [])
    :ok
  rescue
    error in Postgrex.Error ->
      if error.postgres[:code] == :undefined_table do
        Enum.each(tables, &truncate_table(repo, &1))
      else
        reraise error, __STACKTRACE__
      end
  end

  defp truncate_table(repo, table) do
    Ecto.Adapters.SQL.query!(repo, ~s(TRUNCATE TABLE "#{table}" RESTART IDENTITY CASCADE), [])
  rescue
    error in Postgrex.Error ->
      if error.postgres[:code] == :undefined_table do
        :ok
      else
        reraise """
                Could not truncate "#{table}": #{Exception.message(error)}

                Cleanup failing silently lets committed rows leak into later
                tests. If this is a permissions error, the test role needs
                ownership of the table and its sequence.
                """,
                __STACKTRACE__
      end
  end

  @doc "Fails the run if any `tenant_*` schema exists on `repo` (`tenancy/FR-001`)."
  @spec refute_tenant_schemas!(module()) :: :ok
  def refute_tenant_schemas!(repo) do
    {:ok, %{rows: rows}} =
      Ecto.Adapters.SQL.query(
        repo,
        "SELECT nspname FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'",
        []
      )

    case rows do
      [] ->
        :ok

      rows ->
        raise """
        A `:real_schemas` test left #{length(rows)} tenant schema(s) behind: #{Enum.map_join(rows, ", ", fn [schema] -> schema end)}

        `tenancy/FR-001` forbids per-tenant schemas. The test that ran
        immediately before this failure is the one that created it.
        """
    end
  end

  @doc "Changeset errors as a map of messages."
  @spec errors_on(Ecto.Changeset.t()) :: map()
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
