defmodule Lagrange.Platform.Release.RehearsalExport do
  @moduledoc """
  The sanitized export of the platform database the rehearsal loads
  (`platform/FR-229`). It runs against a scratch cluster restored from the
  newest backup, never the serving one.

  Text a vocabulary does not declare becomes `r-` plus a salted hash, so
  unique indexes still hold and nothing reads back; atoms, enums and
  vocabulary words, `schema_migrations` and every non-text column keep their
  stored value. Map columns keep their keys. Each registered extension's `rehearsal_rewrites/0` then
  runs in order on the copy (hosting re-encrypts its credentials under the key the
  process was started with). The scan
  then refuses, naming table and column, when a host secret survives.
  """

  @secret_name ~r/KEY|SECRET|TOKEN|PASS|CREDENTIAL/i
  @min_secret 8
  @salt_bytes 16

  @columns """
  SELECT c.table_name, c.column_name, c.data_type, c.udt_name, c.character_maximum_length
  FROM information_schema.columns c
  JOIN information_schema.tables t USING (table_schema, table_name)
  WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE'
    AND c.table_name <> 'schema_migrations' AND c.is_generated = 'NEVER'
    AND (c.data_type IN ('text', 'character varying', 'json', 'jsonb')
         OR c.udt_name IN ('citext', '_text', '_varchar'))
  ORDER BY c.table_name, c.ordinal_position
  """

  @scrub_function """
  CREATE OR REPLACE FUNCTION pg_temp.rehearsal_scrub(j jsonb, salt bytea) RETURNS jsonb
  LANGUAGE plpgsql AS $$
  BEGIN
    CASE jsonb_typeof(j)
      WHEN 'string' THEN
        RETURN to_jsonb('r-' || encode(sha256(convert_to(j #>> '{}', 'UTF8') || salt), 'hex'));
      WHEN 'object' THEN
        RETURN coalesce((SELECT jsonb_object_agg(k, pg_temp.rehearsal_scrub(v, salt))
                         FROM jsonb_each(j) AS e(k, v)), '{}'::jsonb);
      WHEN 'array' THEN
        RETURN coalesce((SELECT jsonb_agg(pg_temp.rehearsal_scrub(v, salt) ORDER BY n)
                         FROM jsonb_array_elements(j) WITH ORDINALITY AS e(v, n)), '[]'::jsonb);
      ELSE RETURN j;
    END CASE;
  END $$
  """

  @doc """
  The `{table, column}` pairs whose Ash type keeps its stored value as text: an
  atom, an enum or a vocabulary word, read from the resources of the repo's
  application's domains.
  """
  @spec kept() :: MapSet.t({String.t(), String.t()})
  def kept do
    Lagrange.Platform.Release.repo().config()[:otp_app]
    |> Lagrange.Config.ash_domains()
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.filter(&(Ash.Resource.Info.data_layer(&1) == AshPostgres.DataLayer))
    |> Enum.flat_map(fn resource ->
      table = AshPostgres.DataLayer.Info.table(resource)

      for attribute <- Ash.Resource.Info.attributes(resource),
          word?(attribute.type),
          do: {table, to_string(attribute.source || attribute.name)}
    end)
    |> MapSet.new()
  end

  defp word?({:array, type}), do: word?(type)

  defp word?(type) do
    type = Ash.Type.get_type(type)

    type == Ash.Type.Atom or
      (Code.ensure_loaded?(type) and function_exported?(type, :values, 0) and
         function_exported?(type, :match, 1))
  end

  @doc """
  Rewrites the database in place. `opts`: `:repo`, `:kept` (default `kept/0`),
  `:salt`, `:tables` (default every public table).
  """
  @spec sanitize(keyword()) :: {:ok, %{String.t() => [String.t()]}}
  def sanitize(opts \\ []) do
    repo = Keyword.get_lazy(opts, :repo, &Lagrange.Platform.Release.repo/0)
    kept = Keyword.get_lazy(opts, :kept, &kept/0)
    salt = Keyword.get_lazy(opts, :salt, fn -> :crypto.strong_rand_bytes(@salt_bytes) end)
    tables = Keyword.get(opts, :tables)

    {:ok, rewritten} =
      repo.transaction(fn ->
        replica(repo)
        query!(repo, @scrub_function, [])

        repo
        |> query!(@columns, [])
        |> Map.fetch!(:rows)
        |> Enum.reject(fn [table, column | _] ->
          MapSet.member?(kept, {table, column}) or (tables && table not in tables)
        end)
        |> Enum.map(&scrub(repo, &1, salt))
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      end)

    rewrite(repo, opts)
    {:ok, rewritten}
  end

  defp replica(repo) do
    query!(repo, "SET LOCAL session_replication_role = replica", [], mode: :savepoint)
  rescue
    Postgrex.Error -> :ok
  end

  @doc """
  The `{name, fun}` rewrites every registered extension declares through
  `rehearsal_rewrites/0`, in registration order.
  """
  @spec rewrites() :: [{String.t(), (module(), keyword() -> term())}]
  def rewrites do
    :lagrange_kernel
    |> Lagrange.Config.get_env(:product)
    |> Lagrange.Platform.Application.contributors()
    |> Enum.flat_map(&Lagrange.Extension.get(&1, :rehearsal_rewrites))
  end

  defp rewrite(repo, opts) do
    for {_name, fun} <- Keyword.get_lazy(opts, :rewrites, &rewrites/0), do: fun.(repo, opts)
    :ok
  end

  defp scrub(repo, [table, column, data_type, udt, max], salt) do
    set =
      cond do
        data_type in ["jsonb", "json"] ->
          cast = if data_type == "json", do: "::json", else: ""
          ~s|"#{column}" = pg_temp.rehearsal_scrub("#{column}"::jsonb, $1)#{cast}|

        udt in ["_text", "_varchar"] ->
          ~s|"#{column}" = ARRAY(SELECT #{hash("u", max)} FROM unnest("#{column}") AS u)|

        true ->
          ~s|"#{column}" = #{hash(~s("#{column}"), max)}|
      end

    query!(repo, ~s|UPDATE "#{table}" SET #{set} WHERE "#{column}" IS NOT NULL|, [salt])
    {table, column}
  end

  defp hash(expression, max) do
    sql = "'r-' || encode(sha256(convert_to(#{expression}::text, 'UTF8') || $1::bytea), 'hex')"
    "left(#{sql}, #{max || 66})"
  end

  @doc """
  Names the first table and column still holding a value of a file under
  `:secrets_dir` or a secret-named value in `:env_file`. `opts`: `:repo`,
  `:secrets_dir`, `:env_file`, `:tables`.
  """
  @spec scan(keyword()) :: :ok | {:error, String.t()}
  def scan(opts \\ []) do
    repo = Keyword.get_lazy(opts, :repo, &Lagrange.Platform.Release.repo/0)
    secrets = secret_values(opts)
    tables = Keyword.get(opts, :tables)

    columns =
      repo
      |> query!(@columns, [])
      |> Map.fetch!(:rows)
      |> Enum.filter(fn [table | _] -> is_nil(tables) or table in tables end)

    hit =
      Enum.find_value(columns, fn [table, column | _] ->
        Enum.find_value(secrets, fn secret ->
          found?(repo, table, column, secret) && "#{table}.#{column}"
        end)
      end)

    if hit,
      do: {:error, "the export would hold a host secret in #{hit}; nothing was written"},
      else: :ok
  end

  defp found?(repo, table, column, secret) do
    sql = ~s|SELECT 1 FROM "#{table}" WHERE position($1 in "#{column}"::text) > 0 LIMIT 1|
    query!(repo, sql, [secret]).num_rows > 0
  end

  defp secret_values(opts) do
    files =
      opts
      |> Keyword.get_lazy(:secrets_dir, fn -> Path.join(etc(), "secrets") end)
      |> Path.join("*")
      |> Path.wildcard()
      |> Enum.filter(&File.regular?/1)
      |> Enum.map(&(&1 |> File.read!() |> String.trim()))

    env =
      opts
      |> Keyword.get_lazy(:env_file, fn -> Path.join(etc(), "#{product()}.env") end)
      |> read_env()

    Enum.filter(files ++ env, &(byte_size(&1) >= @min_secret))
  end

  defp product, do: Lagrange.Platform.Release.repo().config()[:otp_app]
  defp etc, do: Path.join("/etc", to_string(product()))

  defp read_env(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [name, value] <- [String.split(line, "=", parts: 2)],
            Regex.match?(@secret_name, name),
            do: String.trim(value, "\"") |> String.trim("'")

      {:error, _} ->
        []
    end
  end

  @doc """
  Sanitizes, scans, dumps the database in custom format and encrypts the dump
  to `LAGRANGE_REHEARSAL_RECIPIENT`, leaving `latest.dump.age` in `dir`.
  """
  @spec run(Path.t(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run(dir, opts \\ []) do
    repo = Keyword.get_lazy(opts, :repo, &Lagrange.Platform.Release.repo/0)

    with {:ok, recipient} <- recipient(opts),
         {:ok, rewritten} <- sanitize(opts),
         :ok <- scan(opts),
         {:ok, dump} <- dump(repo, dir),
         {:ok, path} <- encrypt_dump(dump, recipient, dir) do
      {:ok, "#{path}: #{map_size(rewritten)} tables rewritten"}
    end
  end

  defp recipient(opts) do
    case Keyword.get_lazy(opts, :recipient, fn ->
           System.get_env("LAGRANGE_REHEARSAL_RECIPIENT")
         end) do
      value when value in [nil, ""] -> {:error, "LAGRANGE_REHEARSAL_RECIPIENT is not set"}
      value -> {:ok, value}
    end
  end

  defp dump(repo, dir) do
    config = repo.config()
    path = Path.join(dir, "latest.dump")
    host = config[:socket_dir] || config[:hostname] || "localhost"

    args = [
      "--format=custom",
      "--file",
      path,
      "-h",
      host,
      "-p",
      to_string(config[:port] || 5432),
      "-U",
      to_string(config[:username]),
      config[:database]
    ]

    case System.cmd("pg_dump", args, stderr_to_stdout: true) do
      {_, 0} -> {:ok, path}
      {out, code} -> {:error, "pg_dump exited #{code}: #{String.slice(out, -400, 400)}"}
    end
  end

  defp encrypt_dump(dump, recipient, dir) do
    path = Path.join(dir, "latest.dump.age")

    result =
      System.cmd("age", ["-r", recipient, "-o", path, dump], stderr_to_stdout: true)

    File.rm(dump)

    case result do
      {_, 0} -> {:ok, path}
      {out, code} -> {:error, "age exited #{code}: #{String.slice(out, -400, 400)}"}
    end
  end

  defp query!(repo, sql, params, opts \\ []),
    do: Ecto.Adapters.SQL.query!(repo, sql, params, opts)
end
