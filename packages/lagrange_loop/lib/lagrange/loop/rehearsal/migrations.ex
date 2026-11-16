defmodule Lagrange.Loop.Rehearsal.Migrations do
  @moduledoc """
  The checkout's loop migrations the loop's database has not run, applied
  on the calling process's connection inside the transaction it holds, so
  that they roll back with it (`coding-loop/FR-378`). `Ecto.Migrator` runs
  each migration in a task of its own, on another connection that would
  commit it, and takes a lock on `schema_migrations` that a host's `setup`
  would then wait on; this runs the migration's commands in the caller and
  takes no lock. `Lagrange.Loop.Rehearsal.migrate/1` calls it in the sandbox.

  A pending migration that alters a table takes its ACCESS EXCLUSIVE lock,
  and every statement of the live loop on that table queues behind the
  waiting migration. Each statement of the migrations therefore waits at
  most the lock timeout, after which the rehearsal stops, naming the table,
  rather than stall the live loop.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Repo

  @lock_timeout_ms 5_000
  @statement {__MODULE__, :statement}

  @doc """
  Applies the pending migrations of `dir` in version order: `:ok`, or
  `{:error, text}` naming the migration that cannot run in a transaction,
  that failed, or that waited longer than `:lock_timeout_ms` (default
  #{@lock_timeout_ms}) for a lock, with the table it waited on. Records no
  version; the transaction's own lock timeout is back as it was after `:ok`.
  """
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def run(dir, opts \\ []) do
    case pending(dir) do
      [] ->
        :ok

      pending ->
        ms = Keyword.get(opts, :lock_timeout_ms, @lock_timeout_ms)
        %{rows: [[before]]} = Repo.query!("SELECT current_setting('lock_timeout')")
        lock_timeout!("#{ms}ms")

        with :ok <- Enum.reduce_while(pending, :ok, &apply_one(&1, &2, ms)) do
          lock_timeout!(before)
          :ok
        end
    end
  end

  defp lock_timeout!(value),
    do: Repo.query!("SELECT set_config('lock_timeout', $1, true)", [value])

  defp apply_one({version, file}, :ok, ms) do
    module = module!(file)
    name = Path.basename(file)

    if module.__migration__()[:disable_ddl_transaction] do
      {:halt,
       {:error,
        "the pending loop migration #{name} disables its DDL transaction, so the rehearsal " <>
          "sandbox cannot apply it: run mix lagrange.loop setup on this machine first"}}
    else
      operation = if function_exported?(module, :up, 0), do: :up, else: :change

      handler = {__MODULE__, self(), version}
      :telemetry.attach(handler, query_event(), &__MODULE__.statement/4, self())

      try do
        Ecto.Migration.Runner.run(Repo, Repo.config(), version, module, :forward, operation, :up,
          log: false
        )

        {:cont, :ok}
      rescue
        error in Postgrex.Error ->
          {:halt, {:error, failed(name, error, ms)}}

        error ->
          {:halt,
           {:error,
            "the pending loop migration #{name} failed in the rehearsal sandbox: " <>
              Exception.message(error)}}
      after
        :telemetry.detach(handler)
        Process.delete(:ecto_migration)
        Process.delete(@statement)
      end
    end
  end

  # The lock timeout names no table, so the statement that waited, which does, is kept from the
  # repo's query event of this process.
  defp failed(name, %Postgrex.Error{postgres: %{code: :lock_not_available}}, ms) do
    statement = Process.get(@statement, "one of its statements")

    "the pending loop migration #{name} waited more than #{ms} ms for a lock the live loop " <>
      "holds, at #{statement}: the rehearsal stops rather than stall the loop's database on " <>
      "that table; rehearse again when the loop leaves it, or run mix lagrange.loop setup first"
  end

  defp failed(name, error, _ms),
    do:
      "the pending loop migration #{name} failed in the rehearsal sandbox: " <>
        Exception.message(error)

  defp query_event,
    do: Keyword.get(Repo.config(), :telemetry_prefix, [:lagrange, :loop, :repo]) ++ [:query]

  @doc false
  def statement(_event, _measurements, %{query: query}, pid) when pid == self(),
    do: Process.put(@statement, query)

  def statement(_event, _measurements, _metadata, _pid), do: :ok

  @doc "`{version, file}` of each migration file of `dir` whose version the database has not run."
  @spec pending(Path.t()) :: [{non_neg_integer(), Path.t()}]
  def pending(dir) do
    source = Keyword.get(Repo.config(), :migration_source, "schema_migrations")

    run =
      case Repo.query!("SELECT to_regclass($1) IS NOT NULL", [source]) do
        %{rows: [[true]]} -> List.flatten(Repo.query!(~s(SELECT version FROM "#{source}")).rows)
        _ -> []
      end

    Enum.sort(
      for file <- Path.wildcard(Path.join([dir, "**", "*.exs"])),
          {version, "_" <> _} <- [Integer.parse(Path.basename(file))],
          version not in run,
          do: {version, file}
    )
  end

  # The migration module a file defines, compiled once per content: a preflight and the turn
  # each apply the same pending file.
  defp module!(file) do
    key = {__MODULE__, file, :erlang.md5(File.read!(file))}

    case :persistent_term.get(key, nil) do
      nil ->
        module =
          file
          |> Code.compile_file()
          |> Enum.map(&elem(&1, 0))
          |> Enum.find(&function_exported?(&1, :__migration__, 0)) ||
            raise(ArgumentError, "#{file} defines no Ecto migration")

        :persistent_term.put(key, module)
        module

      module ->
        module
    end
  end
end
