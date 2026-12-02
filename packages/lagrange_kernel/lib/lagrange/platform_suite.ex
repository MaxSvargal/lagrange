defmodule Lagrange.Platform.Suite do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [
      Lagrange.Platform.Application,
      Lagrange.Platform.Config,
      Lagrange.Platform.Release,
      Lagrange.Product
    ]

  @moduledoc """
  What a product's suite needs before its application starts (`testing/FR-920`).
  `LagrangeTestKit.start_platform/1` calls `prepare/2`, the one place the kit reaches
  this package.

  Each contributor's `suite/0` names its fakes as `{app, key, value}` rows and its
  hooks. A value the product's config holds wins over a row, and a row the call's
  `config:` names wins over both. The repo connects as the name table's role, to the
  database and port `LagrangeTestKit.Database` reads for a named server, with the pool
  `Lagrange.TestKit.PoolSize` derives (`testing/FR-060`).
  """

  @compile {:no_warn_undefined, Lagrange.TestKit.PoolSize}

  alias Lagrange.Extension
  alias Lagrange.Platform.Release.Template
  alias Lagrange.Product.Names

  @typedoc "One application key: a keyword value merges with what config holds."
  @type row :: {atom(), term(), term()}

  @doc """
  Writes the suite's config and answers `LagrangeTestKit.start/1`'s options: `repos`,
  `template`, `build` (the triple `Template.build/3` answers), `storage`, `reaper`, `sweeper`
  and an `after` that starts the application named by `app`, then the caller's `after`, whose
  config the sweeper may need, then the sweeper. Without `migrations` there is no `build`, for a VM that only boots the
  application on a database a suite made. Options: `app`, `migrations`, `deps`, `repos` (further repos), `oban`,
  `config` (rows), `after`, `roles` (`[owner: o, app: a]`, whose owner builds the template,
  `testing/FR-1182`), and `reaper` or `sweeper`, where `false` or a module replaces
  the extension's.
  """
  @spec prepare(module(), keyword()) :: keyword()
  def prepare(product, opts) do
    if Lagrange.Config.fetch_env(:lagrange_kernel, :product) == :error,
      do: Application.put_env(:lagrange_kernel, :product, product)

    repo = Lagrange.Platform.Config.repo()
    connect(repo, Names.table(product))

    suites =
      Enum.map(Lagrange.Platform.Application.contributors(product), &Extension.get(&1, :suite))

    Enum.each(Enum.flat_map(suites, &Keyword.get(&1, :config, [])), &default/1)
    Enum.each(Keyword.get(opts, :config, []), &override/1)

    Application.put_env(:lagrange_kernel, __MODULE__,
      oban: Keyword.merge([testing: :manual], Keyword.get(opts, :oban, []))
    )

    hooks =
      Enum.reduce(suites, [], &Keyword.merge(&2, Keyword.take(&1, [:reaper, :sweeper, :storage])))

    sweeper = Keyword.get(opts, :sweeper, hooks[:sweeper])

    build =
      opts[:migrations] &&
        Template.build(opts[:migrations], opts[:deps], opts[:roles] || repo.config()[:username])

    [
      repos: Enum.uniq([repo | Keyword.get(opts, :repos, [])]),
      template: Keyword.get(opts, :template, Lagrange.Platform.Release.template_files()),
      build: build,
      storage: Keyword.get(opts, :storage, storage(hooks[:storage])),
      reaper: Keyword.get(opts, :reaper, hooks[:reaper]),
      sweeper: sweeper,
      after: fn ->
        :ok = start(opts[:app], product)
        if fun = opts[:after], do: fun.()
        if sweeper, do: sweeper.sweep()
      end
    ]
  end

  defp start(app, product) do
    {:ok, _started} = Application.ensure_all_started(app)

    if is_nil(Process.whereis(Lagrange.Platform)) do
      {:ok, _supervisor} =
        Supervisor.start_link([{Lagrange.Platform, product: product}],
          strategy: :one_for_one,
          name: __MODULE__
        )
    end

    :ok
  end

  defp connect(repo, names) do
    held = repo.config()

    connection = [
      username: Lagrange.Env.get("LAGRANGE_TEST_DB_USER") || names.role,
      password: Lagrange.Env.get("LAGRANGE_TEST_DB_PASSWORD") || "app",
      hostname:
        Lagrange.Env.get("LAGRANGE_TEST_DB_HOST") || Lagrange.Env.get("LAGRANGE_DB_HOST") ||
          "localhost",
      port:
        String.to_integer(
          Lagrange.Env.get("LAGRANGE_TEST_DB_PORT") || Lagrange.Env.get("LAGRANGE_DB_PORT") ||
            "5432"
        ),
      database:
        Lagrange.Env.get("LAGRANGE_TEST_DB_NAME") ||
          "#{names.test_database}#{Lagrange.Env.get("MIX_TEST_PARTITION")}",
      pool: Ecto.Adapters.SQL.Sandbox,
      pool_size: Lagrange.TestKit.PoolSize.size()
    ]

    # Ecto answers a pool_size for every repo, so config/0 cannot say a product set one;
    # default/1 keeps a configured one.
    default({held[:otp_app], repo, Keyword.drop(connection, Keyword.keys(held) -- [:pool_size])})
  end

  defp storage(nil), do: nil

  defp storage({app, key}),
    do: {app, key, Keyword.fetch!(Application.get_env(app, key, []), :root)}

  # A value equal to the one the package ships in its `.app` is not the product's.
  defp default({app, key, value}) do
    _loaded_or_not = Application.load(app)
    shipped = shipped(app, key)

    case Application.fetch_env(app, key) do
      {:ok, held} when {:ok, held} != shipped ->
        if Keyword.keyword?(value), do: Application.put_env(app, key, Keyword.merge(value, held))

      _unset ->
        Application.put_env(app, key, value)
    end
  end

  defp shipped(app, key) do
    with {:ok, [{:application, ^app, spec}]} <- :file.consult(:code.where_is_file(~c"#{app}.app")),
         do: spec |> Keyword.get(:env, []) |> Keyword.fetch(key)
  end

  defp override({app, key, value}) do
    held = Application.get_env(app, key, [])

    if Keyword.keyword?(value) and Keyword.keyword?(held),
      do: Application.put_env(app, key, Keyword.merge(held, value)),
      else: Application.put_env(app, key, value)
  end
end
