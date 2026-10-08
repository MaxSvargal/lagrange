defmodule AxonnKit.Extensions do
  @moduledoc """
  The PostgreSQL extensions a generated application's Repo installs
  (`sandbox/FR-247`).
  """

  @postgres ~w(vector pg_trgm citext btree_gist unaccent ltree)

  @doc "The extensions the platform creates in every application database."
  @spec postgres() :: [String.t()]
  def postgres, do: @postgres

  @doc "The value of a generated Repo's `installed_extensions/0`, which `mix ash.codegen` migrates."
  @spec installed() :: [String.t() | module()]
  def installed, do: ["ash-functions", AxonnKit.Extensions.Migration]

  @doc "The extensions a generated Repo reports at runtime, so AshPostgres offers their functions."
  @spec available() :: [String.t()]
  def available, do: ["ash-functions" | @postgres]

  @doc "The extension callbacks of a generated Repo, indented for its module body."
  @spec repo_callbacks() :: String.t()
  def repo_callbacks do
    """
      @available ~w(#{Enum.join(available(), " ")})

      @impl true
      def installed_extensions, do: #{inspect(installed())}

      @impl true
      def init(type, config) do
        with {:ok, config} <- super(type, config) do
          {:ok, Keyword.put(config, :installed_extensions, @available)}
        end
      end
    """
  end
end

defmodule AxonnKit.Extensions.Migration do
  @moduledoc """
  The `AshPostgres.CustomExtension` that creates `AxonnKit.Extensions.postgres/0`
  in a generated application's first migration, skipping with a warning any
  the server cannot create, so a database missing one still migrates
  (`sandbox/FR-247`).
  """

  @name "axonn_extensions"
  @version 1
  @unavailable "insufficient_privilege OR feature_not_supported OR undefined_file"

  @doc false
  def extension, do: {@name, @version, &install/1, &uninstall/1}

  @doc false
  def install(version) when version >= @version, do: ""

  def install(_version) do
    ~s|execute("""\n#{sql(AxonnKit.Extensions.postgres())}""")|
  end

  @doc false
  def uninstall(_version), do: ""

  @doc "One statement that creates each of `names`, skipping those the server refuses."
  @spec sql([String.t()]) :: String.t()
  def sql(names) do
    """
    DO $$
    DECLARE extension text;
    BEGIN
      FOREACH extension IN ARRAY ARRAY[#{Enum.map_join(names, ", ", &"'#{&1}'")}] LOOP
        BEGIN
          EXECUTE format('CREATE EXTENSION IF NOT EXISTS %I', extension);
        EXCEPTION WHEN #{@unavailable} THEN
          RAISE WARNING 'extension % is not available on this server', extension;
        END;
      END LOOP;
    END
    $$;
    """
  end
end
