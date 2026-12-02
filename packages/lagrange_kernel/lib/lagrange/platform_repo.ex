defmodule Lagrange.Platform.Repo do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [Lagrange.Platform.Config],
    dirty_xrefs: [Lagrange.Platform]

  @moduledoc """
  Defines a release's repository with the platform's extensions and settings
  (`platform/FR-047`): `use Lagrange.Platform.Repo, otp_app: :app`.

  `pool_size: Module` replaces a configured `pool_size: :derived` with
  `Module.default(otp_app: app)`, as `Lagrange.Platform.Repo.PoolSize` derives
  it; a configured `{m, f, a}` pool size is replaced with its
  result.

  Each Ash transaction starts by setting the tenant its action recorded, for
  the row-level security policies (`platform/FR-078`), and `with_tenant/2`
  runs a function in a transaction with the tenant set.

  `<Repo>.TenantReads` runs `all`, `one` and `exists?` of a query whose
  `data_layer` context names a tenant in a transaction with that tenant set,
  and delegates every other function to the repo (`platform/FR-249`).
  """
  @moduledoc tier: :extension

  @reads [all: 1, all: 2, one: 1, one: 2, exists?: 1, exists?: 2]

  @doc false
  def __after_compile__(env, _bytecode) do
    repo = env.module
    body = {:__block__, [], [reads(repo) | delegates(repo)]}
    Module.create(repo.__tenant_reads__(), body, Macro.Env.location(env))
  end

  defp delegates(repo) do
    for {name, arity} <- repo.__info__(:functions), {name, arity} not in @reads do
      args = Macro.generate_arguments(arity, __MODULE__)
      quote do: defdelegate(unquote(name)(unquote_splicing(args)), to: unquote(repo))
    end
  end

  defp reads(repo) do
    quote do
      @moduledoc "The reads of `#{inspect(unquote(repo))}` in their tenant's transaction (`platform/FR-249`)."
      @moduledoc tier: :internal

      def all(queryable, opts \\ []),
        do: in_tenant(queryable, fn -> unquote(repo).all(queryable, opts) end)

      def one(queryable, opts \\ []),
        do: in_tenant(queryable, fn -> unquote(repo).one(queryable, opts) end)

      def exists?(queryable, opts \\ []),
        do: in_tenant(queryable, fn -> unquote(repo).exists?(queryable, opts) end)

      defp in_tenant(
             %{__ash_bindings__: %{context: %{data_layer: %{tenant: tenant}}}},
             fun
           )
           when not is_nil(tenant) do
        {:ok, result} =
          unquote(repo).transaction(fn ->
            Lagrange.Resource.RowLevelSecurity.set(unquote(repo), tenant)
            fun.()
          end)

        result
      end

      defp in_tenant(_queryable, fun), do: fun.()
    end
  end

  defmacro __using__(opts) do
    otp_app = Keyword.fetch!(opts, :otp_app)
    pool_size = Keyword.get(opts, :pool_size)

    quote do
      use AshPostgres.Repo, otp_app: unquote(otp_app)

      @impl AshPostgres.Repo
      def installed_extensions, do: ["ash-functions", "uuid-ossp", "citext"]

      @impl AshPostgres.Repo
      def min_pg_version, do: %Version{major: 17, minor: 0, patch: 0}

      @impl AshPostgres.Repo
      def on_transaction_begin(reason),
        do: Lagrange.Resource.RowLevelSecurity.begin(__MODULE__, reason)

      @doc "Runs `fun` in a transaction whose row-level security tenant is `tenant`."
      def with_tenant(tenant, fun) when is_function(fun, 0) do
        transaction(fn ->
          Lagrange.Resource.RowLevelSecurity.set(__MODULE__, tenant)
          fun.()
        end)
      end

      @after_compile Lagrange.Platform.Repo

      @doc false
      def __tenant_reads__, do: __MODULE__.TenantReads

      @impl Ecto.Repo
      def init(type, config) do
        {:ok, config} = super(type, config)
        {:ok, Keyword.replace_lazy(config, :pool_size, &__pool_size__/1)}
      end

      defoverridable init: 2

      if unquote(pool_size) do
        defp __pool_size__(:derived),
          do: unquote(pool_size).default(otp_app: unquote(otp_app))
      end

      defp __pool_size__({m, f, a}), do: apply(m, f, a)
      defp __pool_size__(set), do: set

      if Mix.env() == :test do
        @impl Ecto.Repo
        def default_options(_operation) do
          Lagrange.Owner.lookup()
          []
        end
      end
    end
  end
end
