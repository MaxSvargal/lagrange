defmodule Lagrange.Platform.Repo do
  use Boundary, top_level?: true, check: [in: false, out: false]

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
  """
  @moduledoc tier: :extension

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
