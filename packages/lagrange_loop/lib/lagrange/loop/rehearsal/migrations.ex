defmodule Lagrange.Loop.Rehearsal.Migrations do
  @moduledoc """
  The checkout's loop migrations the loop's database has not run, applied
  on the calling process's connection inside the transaction it holds, so
  that they roll back with it (`coding-loop/FR-378`). `Ecto.Migrator` runs
  each migration in a task of its own, on another connection that would
  commit it, and takes a lock on `schema_migrations` that a host's `setup`
  would then wait on; this runs the migration's commands in the caller and
  takes no lock. `Lagrange.Loop.Rehearsal.migrate/1` calls it in the sandbox.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Repo

  @doc """
  Applies the pending migrations of `dir` in version order: `:ok`, or
  `{:error, text}` naming the migration that cannot run in a transaction or
  that failed. Records no version.
  """
  @spec run(Path.t()) :: :ok | {:error, String.t()}
  def run(dir), do: dir |> pending() |> Enum.reduce_while(:ok, &apply_one/2)

  defp apply_one({version, file}, :ok) do
    module = module!(file)
    name = Path.basename(file)

    if module.__migration__()[:disable_ddl_transaction] do
      {:halt,
       {:error,
        "the pending loop migration #{name} disables its DDL transaction, so the rehearsal " <>
          "sandbox cannot apply it: run mix lagrange.loop setup on this machine first"}}
    else
      operation = if function_exported?(module, :up, 0), do: :up, else: :change

      try do
        Ecto.Migration.Runner.run(Repo, Repo.config(), version, module, :forward, operation, :up,
          log: false
        )

        {:cont, :ok}
      rescue
        error ->
          {:halt,
           {:error,
            "the pending loop migration #{name} failed in the rehearsal sandbox: " <>
              Exception.message(error)}}
      after
        Process.delete(:ecto_migration)
      end
    end
  end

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
