defmodule Lagrange.Platform.Migrations do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Migrates a release's repo over each layer's `priv/repo/migrations`, marking
  the parts of a split migration as applied where the database applied the
  migration before it was split (`platform/FR-047`, `platform/FR-048`).

  The layers are the repo config's `migration_apps`, lowest first. Without
  it, a product that declares an `extensions` section migrates the kernel's
  layers, each registered extension's `migrations_path/0`, then the repo's
  `otp_app` (`platform/FR-072`); any other, the repo's `otp_app`. The
  `:lagrange_platform` compatibility package stands for the kernel, billing
  and storage layers.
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

    case {config[:migration_apps], registered()} do
      {nil, nil} ->
        own

      {nil, extensions} ->
        layers = Enum.map(extensions, &Lagrange.Extension.get(&1.module, :migrations_path))
        Enum.uniq(dirs(@kernel) ++ Enum.reject(layers, &is_nil/1) ++ own)

      {apps, _extensions} ->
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

  defp registered do
    with {:ok, product} <- Lagrange.Config.fetch_env(:lagrange_platform, :product),
         true <-
           Code.ensure_loaded?(product) and function_exported?(product, :spark_dsl_config, 0) do
      Lagrange.Product.Info.extensions(product)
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
  `migrate/3` in two passes when a pending migration is
  marked `@contraction true`: the pending ones before it, then `moves`, then
  the rest, so a contraction's guard finds the data already moved. Answers
  `moves`' error without applying the contraction.
  """
  @spec migrate_moving(Ecto.Repo.t(), [Path.t()] | nil, (-> :ok | {:error, term()}), keyword()) ::
          {:ok, [integer()]} | {:error, term()}
  def migrate_moving(repo, paths, moves, opts \\ []) do
    paths = paths || paths(repo)
    mark_splits(repo, paths, opts)

    with {:ok, before} <- before_contraction(repo, paths, moves, opts) do
      {:ok, before ++ Ecto.Migrator.run(repo, paths, :up, Keyword.put(opts, :all, true))}
    end
  end

  defp before_contraction(repo, paths, moves, opts) do
    case pending_contraction(repo, paths, opts) do
      nil ->
        {:ok, []}

      version ->
        before = Ecto.Migrator.run(repo, paths, :up, Keyword.put(opts, :to, version - 1))
        with :ok <- moves.(), do: {:ok, before}
    end
  end

  defp pending_contraction(repo, paths, opts) do
    applied = MapSet.new(Ecto.Migrator.migrated_versions(repo, opts))

    paths
    |> files()
    |> Enum.reject(fn {version, _file} -> MapSet.member?(applied, version) end)
    |> Enum.filter(fn {_version, file} -> Regex.match?(@contraction, File.read!(file)) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.min(fn -> nil end)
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
