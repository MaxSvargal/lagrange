defmodule AxonnKit.Extensions do
  @moduledoc """
  The PostgreSQL extensions a generated application's Repo installs
  (`sandbox/FR-247`).
  """

  @postgres ~w(vector pg_trgm citext btree_gist unaccent ltree)

  @doc "The extensions the platform creates in every application database."
  @spec postgres() :: [String.t()]
  def postgres, do: @postgres

  @doc """
  The value of a generated Repo's `installed_extensions/0`. AshPostgres reads
  the six names at runtime to offer their functions; `snapshot/0` keeps
  `mix ash.codegen` from creating them other than through
  `AxonnKit.Extensions.Migration`.
  """
  @spec installed() :: [String.t() | module()]
  def installed, do: ["ash-functions", AxonnKit.Extensions.Migration | @postgres]

  @doc "Where a generated Repo's extension snapshot lives."
  @spec snapshot_path() :: String.t()
  def snapshot_path, do: "priv/resource_snapshots/repo/extensions.json"

  @doc "The extension snapshot that records the six as created by the migration."
  @spec snapshot() :: String.t()
  def snapshot do
    names = Enum.map_join(@postgres, ",\n    ", &~s("#{&1}"))
    "{\n  \"installed\": [\n    #{names}\n  ]\n}\n"
  end

  @doc "The extension callback of a generated Repo, indented for its module body."
  @spec repo_callbacks() :: String.t()
  def repo_callbacks do
    """
      @impl true
      def installed_extensions, do: #{inspect(installed())}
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
