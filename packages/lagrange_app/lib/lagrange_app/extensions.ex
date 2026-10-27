defmodule LagrangeApp.Extensions do
  @moduledoc """
  The PostgreSQL extensions a generated application's Repo installs
  (`sandbox/FR-247`).
  """

  @postgres ~w(vector pg_trgm citext btree_gist unaccent ltree)

  @doc "The extensions the platform creates in every application database."
  @spec postgres() :: [String.t()]
  def postgres, do: @postgres
end

defmodule LagrangeApp.Extensions.Migration do
  @moduledoc """
  The `AshPostgres.CustomExtension` that creates `LagrangeApp.Extensions.postgres/0`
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
    ~s|execute("""\n#{sql(LagrangeApp.Extensions.postgres())}""")|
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
