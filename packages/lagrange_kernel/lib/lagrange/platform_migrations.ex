defmodule Lagrange.Platform.Migrations do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [Lagrange.Platform.Application, Lagrange.Platform.RowLevelSecurity, Lagrange.Poll],
    dirty_xrefs: [Lagrange.Platform.Release, Lagrange.Platform.Release.Database]

  @moduledoc """
  Migrates a release's repo over each layer's `priv/repo/migrations`, marking
  the parts of a split migration as applied where the database applied the
  migration before it was split (`platform/FR-047`, `platform/FR-048`).

  The layers are the repo config's `migration_apps`, lowest first. Without
  it, a product migrates the kernel's layers, the `migrations_path/0` of each
  extension it runs, then the repo's `otp_app` (`platform/FR-072`); a repo with
  no product, the `otp_app` alone. The `:lagrange_platform` compatibility
  package stands for the kernel, billing and storage layers.
  """
  @moduledoc tier: :internal

  @splits_file Path.expand("../../priv/repo/splits.exs", __DIR__)
  @external_resource @splits_file
  @splits @splits_file |> Code.eval_file() |> elem(0)
  @kernel [:lagrange_platform, :lagrange_kernel, :lagrange_engine, :lagrange_observability]
  @platform [:lagrange_kernel, :lagrange_billing, :lagrange_storage]
  @contraction ~r/^\s*@contraction\s+true\b/m

  @doc "Each split migration's version and the versions split from it."
  @spec splits() :: %{integer() => [integer()]}
  def splits, do: @splits

  @doc "The migration directories of `repo`'s layers."
  @spec paths(Ecto.Repo.t()) :: [Path.t()]
  def paths(repo) do
    config = repo.config()
    own = dirs([Keyword.fetch!(config, :otp_app)])

    case {config[:migration_apps], product()} do
      {nil, nil} ->
        own

      {nil, product} ->
        running = Lagrange.Platform.Application.extensions(product)
        layers = for {extension, _options} <- running, do: migrations_path(extension)
        Enum.uniq(dirs(@kernel) ++ Enum.reject(layers, &is_nil/1) ++ own)

      {apps, _product} ->
        dirs(apps)
    end
  end

  defp dirs(apps) do
    for app <- Enum.flat_map(apps, &layer/1), uniq: true do
      Application.app_dir(app, "priv/repo/migrations")
    end
  end

  defp layer(app) do
    cond do
      app == :lagrange_platform -> Enum.filter(@platform, &present?/1)
      present?(app) -> [app]
      true -> []
    end
  end

  defp present?(app), do: :code.lib_dir(app) != {:error, :bad_name}

  defp migrations_path(extension), do: Lagrange.Extension.get(extension, :migrations_path)

  defp product do
    with {:ok, product} <- Lagrange.Config.fetch_env(:lagrange_kernel, :product),
         true <-
           Code.ensure_loaded?(product) and function_exported?(product, :spark_dsl_config, 0) do
      product
    else
      _ -> nil
    end
  end

  @doc """
  Marks, then applies every pending migration under `paths`; returns the
  versions applied. `opts` go to `Ecto.Migrator.run/4`.
  """
  @spec migrate(Ecto.Repo.t(), [Path.t()], keyword()) :: [integer()]
  def migrate(repo, paths \\ nil, opts \\ []) do
    paths = paths || paths(repo)
    mark_splits(repo, paths, opts)
    Ecto.Migrator.run(repo, paths, :up, Keyword.put(opts, :all, true))
  end

  @doc """
  `migrate/3` that stops before each pending migration marked `@contraction
  true`, in version order, and calls `report/0` of each module its `@moves [...]`
  names, any other `@moves` value being the migration's own (`deployment/FR-089`, `deployment/FR-090`), so a contraction's guard
  finds the data already moved. Answers a move's error, or names a module the
  release cannot call, with that contraction unapplied.
  """
  @spec migrate_moving(Ecto.Repo.t(), [Path.t()] | nil, keyword()) ::
          {:ok, [integer()]} | {:error, term()}
  def migrate_moving(repo, paths, opts \\ []) do
    paths = paths || paths(repo)
    mark_splits(repo, paths, opts)

    with {:ok, before} <- before_contractions(repo, paths, opts) do
      {:ok, before ++ Ecto.Migrator.run(repo, paths, :up, Keyword.put(opts, :all, true))}
    end
  end

  defp before_contractions(repo, paths, opts) do
    repo
    |> pending_contractions(paths, opts)
    |> Enum.reduce_while({:ok, []}, fn {version, moves}, {:ok, applied} ->
      before = Ecto.Migrator.run(repo, paths, :up, Keyword.put(opts, :to, version - 1))

      case run_moves(version, moves) do
        :ok -> {:cont, {:ok, applied ++ before}}
        error -> {:halt, error}
      end
    end)
  end

  defp pending_contractions(repo, paths, opts) do
    applied = MapSet.new(Ecto.Migrator.migrated_versions(repo, opts))

    for {version, file} <- Enum.sort(files(paths)),
        not MapSet.member?(applied, version),
        source = File.read!(file),
        Regex.match?(@contraction, source),
        do: {version, moves(source)}
  end

  defp moves(source) do
    {_ast, moves} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:@, _, [{:moves, _, [names]}]} = node, moves when is_list(names) ->
          {node, moves ++ for({:__aliases__, _, parts} <- names, do: Module.concat(parts))}

        node, moves ->
          {node, moves}
      end)

    moves
  end

  defp run_moves(version, moves) do
    with :ok <- callable(version, moves) do
      Enum.reduce_while(moves, :ok, fn move, :ok ->
        case Lagrange.Platform.Release.run_operator(&move.report/0) do
          {:ok, line} ->
            IO.puts("setup: move #{inspect(move)} #{line}")
            {:cont, :ok}

          error ->
            {:halt, error}
        end
      end)
    end
  end

  defp callable(version, moves) do
    case Enum.reject(moves, &(Code.ensure_loaded?(&1) and function_exported?(&1, :report, 0))) do
      [] ->
        :ok

      [move | _] ->
        {:error,
         "contraction #{version} names #{inspect(move)}, which this release does not hold"}
    end
  end

  @doc """
  Inserts into `schema_migrations` each part under `paths` of a split
  migration the database has applied, and returns the versions inserted.
  """
  @spec mark_splits(Ecto.Repo.t(), [Path.t()], keyword()) :: [integer()]
  def mark_splits(repo, paths, opts \\ []) do
    listed = MapSet.new(listed(paths))
    applied = MapSet.new(Ecto.Migrator.migrated_versions(repo, opts))

    missing =
      for {version, parts} <- @splits,
          MapSet.member?(applied, version),
          part <- parts,
          MapSet.member?(listed, part),
          not MapSet.member?(applied, part),
          do: part

    if missing != [], do: insert(repo, Enum.sort(missing), opts)
    Enum.sort(missing)
  end

  defp insert(repo, versions, opts) do
    source = repo.config()[:migration_source] || "schema_migrations"
    previous = repo.put_dynamic_repo(Keyword.get(opts, :dynamic_repo, repo.get_dynamic_repo()))

    try do
      repo.query!(
        "INSERT INTO #{source} (version, inserted_at) " <>
          "SELECT unnest($1::bigint[]), now() ON CONFLICT DO NOTHING",
        [versions],
        log: false
      )
    after
      repo.put_dynamic_repo(previous)
    end
  end

  defp listed(paths), do: Enum.map(files(paths), &elem(&1, 0))

  defp files(paths) do
    for path <- paths,
        file <- Path.wildcard(Path.join(path, "*.exs")),
        [_, version] <- [Regex.run(~r/^(\d+)_/, Path.basename(file))],
        do: {String.to_integer(version), file}
  end
end
