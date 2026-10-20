defmodule Axonn.Platform.Repo do
  @moduledoc """
  Defines a release's repository with the platform's extensions and settings
  (`platform/FR-047`): `use Axonn.Platform.Repo, otp_app: :app`.

  `pool_size: Module` replaces a configured `pool_size: :derived` with
  `Module.default()`.
  """

  defmacro __using__(opts) do
    otp_app = Keyword.fetch!(opts, :otp_app)
    pool_size = Keyword.get(opts, :pool_size)

    quote do
      use AshPostgres.Repo, otp_app: unquote(otp_app)

      @impl AshPostgres.Repo
      def installed_extensions, do: ["ash-functions", "uuid-ossp", "citext"]

      @impl AshPostgres.Repo
      def min_pg_version, do: %Version{major: 17, minor: 0, patch: 0}

      if unquote(pool_size) do
        @impl Ecto.Repo
        def init(type, config) do
          {:ok, config} = super(type, config)

          case config[:pool_size] do
            :derived -> {:ok, Keyword.put(config, :pool_size, unquote(pool_size).default())}
            _set -> {:ok, config}
          end
        end
      end

      if Mix.env() == :test do
        @impl Ecto.Repo
        def default_options(_operation) do
          Axonn.Owner.lookup()
          []
        end
      end
    end
  end
end
