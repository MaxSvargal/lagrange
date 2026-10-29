defmodule Lagrange.Hosting.DataStore.PgTools do
  @moduledoc """
  Finds a `pg_dump`/`pg_restore`/`psql` able to talk to a given server.

  `pg_dump` refuses a server whose major version is newer than its own
  ("aborting because of server version mismatch"), and nothing guarantees the
  one first on `PATH` is new enough: a developer host can have PostgreSQL 14
  client tools on `PATH` and 18 under `/opt/homebrew/opt/postgresql@18/bin`,
  against a 17 test server. So the tools are chosen, not assumed.

  ## Resolution

  1. `config :lagrange_hosting, Lagrange.Hosting.DataStore, pg_bin_dir: "/path/to/bin"` --
     taken as-is, and refused with a message if its `pg_dump` is too old. The
     production host sets it (the `platform` role) to the server's own
     `/usr/lib/postgresql/<PG_VERSION>/bin`, so the version check is a formality
     there.
  2. Otherwise the well-known install directories and `PATH`, keeping the
     highest major version that is at least the server's.
  """

  @candidates [
    "/usr/lib/postgresql/*/bin",
    "/opt/homebrew/opt/postgresql@*/bin",
    "/usr/local/opt/postgresql@*/bin",
    "/Applications/Postgres.app/Contents/Versions/*/bin"
  ]

  @typedoc "Absolute paths to the three client tools, all from one directory."
  @type t :: %{
          pg_dump: String.t(),
          pg_restore: String.t(),
          psql: String.t(),
          major: pos_integer(),
          version: String.t()
        }

  @doc "The client tools to use against a server of major version `server_major`."
  @spec resolve(pos_integer()) :: {:ok, t()} | {:error, {:no_pg_tools, String.t()}}
  def resolve(server_major) do
    case Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.DataStore, [])[:pg_bin_dir] do
      dir when is_binary(dir) and dir != "" -> configured(dir, server_major)
      _ -> discovered(server_major)
    end
  end

  defp configured(dir, server_major) do
    case probe(dir) do
      {:ok, %{major: major} = tools} when major >= server_major ->
        {:ok, tools}

      {:ok, %{version: version}} ->
        {:error,
         {:no_pg_tools,
          "pg_bin_dir #{dir} holds #{version}, older than the PostgreSQL #{server_major} server"}}

      :error ->
        {:error,
         {:no_pg_tools, "pg_bin_dir #{dir} holds no runnable pg_dump, pg_restore and psql"}}
    end
  end

  defp discovered(server_major) do
    on_path =
      case System.find_executable("pg_dump") do
        nil -> []
        pg_dump -> [pg_dump |> resolve_link() |> Path.dirname()]
      end

    found =
      @candidates
      |> Enum.flat_map(&Path.wildcard/1)
      |> Kernel.++(on_path)
      |> Enum.uniq()
      |> Enum.flat_map(fn dir ->
        case probe(dir) do
          {:ok, tools} -> [tools]
          :error -> []
        end
      end)

    # A handful of directories at most -- bounded by what is installed.
    case found
         |> Enum.filter(&(&1.major >= server_major))
         |> Enum.max_by(& &1.major, fn -> nil end) do
      nil ->
        seen = Enum.map_join(found, ", ", & &1.version)

        {:error,
         {:no_pg_tools,
          "no pg_dump for a PostgreSQL #{server_major} server; found: " <>
            if(seen == "", do: "none", else: seen) <>
            ". Install postgresql-client-#{server_major} or newer, or set " <>
            "config :lagrange_hosting, Lagrange.Hosting.DataStore, pg_bin_dir: ..."}}

      tools ->
        {:ok, tools}
    end
  end

  defp probe(dir) do
    paths = Map.new(~w(pg_dump pg_restore psql)a, &{&1, Path.join(dir, Atom.to_string(&1))})

    with true <- Enum.all?(Map.values(paths), &executable?/1),
         {out, 0} <- System.cmd(paths.pg_dump, ["--version"], stderr_to_stdout: true),
         [_, major] <- Regex.run(~r/\(PostgreSQL\)\s+(\d+)/, out) do
      {:ok, Map.merge(paths, %{major: String.to_integer(major), version: String.trim(out)})}
    else
      _ -> :error
    end
  rescue
    _ in ErlangError -> :error
  end

  defp executable?(path) do
    match?({:ok, %File.Stat{type: :regular}}, File.stat(path))
  end

  # Homebrew's `/opt/homebrew/bin/pg_dump` is a link into one versioned keg;
  # probe the keg, so the three tools come from the same directory.
  defp resolve_link(path) do
    case :file.read_link_all(String.to_charlist(path)) do
      {:ok, target} -> Path.expand(List.to_string(target), Path.dirname(path))
      _ -> path
    end
  end
end
