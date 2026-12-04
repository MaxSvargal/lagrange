defmodule LagrangeApp.Release do
  @moduledoc """
  What a product's release commands share: starting the product for a
  one-off command with no queue, plugin, cron or server (`deployment/FR-390`),
  and counting its pending migrations without writing (`deployment/FR-391`).
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined, [Ecto.Migrator]}

  @doc """
  Loads `app` and, unless it is already started, merges Oban
  `testing: :manual` and endpoint `server: false` over its settings, then
  starts it and its dependencies. `opts`: `oban:` the Oban config keys
  (`[Oban]`), `endpoints:` the endpoint keys (each key of `app` whose module
  name ends in `Endpoint`), `overrides:` more `{key, keyword}` merged the same way.
  """
  @spec start_offline(atom(), keyword()) :: {:ok, [atom()]} | {:error, term()}
  def start_offline(app, opts \\ []) do
    _loaded = Application.load(app)

    if not List.keymember?(Application.started_applications(), app, 0) do
      # ⚠️ The product's own environment as loaded, not a test's `with_config` over it.
      env = Application.get_all_env(app)
      Application.put_all_env([{app, offline(env, settings(env, opts))}])
    end

    Application.ensure_all_started(app)
  end

  defp settings(env, opts) do
    oban = for key <- Keyword.get(opts, :oban, [Oban]), do: {key, [testing: :manual]}

    endpoints =
      for key <- Keyword.get_lazy(opts, :endpoints, fn -> endpoints(env) end),
          do: {key, [server: false]}

    oban ++ endpoints ++ Keyword.get(opts, :overrides, [])
  end

  defp endpoints(env) do
    for {key, _value} <- env,
        is_atom(key),
        String.ends_with?(Atom.to_string(key), "Endpoint"),
        do: key
  end

  defp offline(env, settings) do
    Enum.reduce(settings, env, fn {key, offline}, env ->
      case Keyword.fetch(env, key) do
        {:ok, own} when is_list(own) -> Keyword.put(env, key, Keyword.merge(own, offline))
        _absent -> env
      end
    end)
  end

  @doc """
  The sorted versions of the migration files under `repo`'s migration paths
  that its `schema_migrations` does not list, from one `select` and no write
  (`deployment/FR-391`); every version when the table does not exist. The
  paths are `migration_paths:` of `config :lagrange_app, LagrangeApp.Release`,
  else the repo's default. Raises when the `select` fails otherwise.
  """
  @spec pending_migrations(module()) :: [integer()]
  def pending_migrations(repo) do
    applied = applied(repo)

    repo
    |> migration_paths()
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.exs")))
    |> Enum.flat_map(&version/1)
    |> Enum.reject(&MapSet.member?(applied, &1))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp applied(repo) do
    source = Keyword.get(repo.config(), :migration_source, "schema_migrations")

    case repo.query(~s(SELECT version FROM "#{source}"), []) do
      {:ok, %{rows: rows}} -> MapSet.new(rows, fn [version] -> version end)
      {:error, %{postgres: %{code: :undefined_table}}} -> MapSet.new()
      {:error, error} -> raise error
    end
  end

  defp migration_paths(repo) do
    :lagrange_app
    |> LagrangeApp.Config.get_env(__MODULE__, [])
    |> Keyword.get_lazy(:migration_paths, fn -> [Ecto.Migrator.migrations_path(repo)] end)
  end

  defp version(file) do
    case Integer.parse(Path.basename(file)) do
      {version, "_" <> _name} -> [version]
      _other -> []
    end
  end
end
