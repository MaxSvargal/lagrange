defmodule LagrangeTestKit.World do
  @moduledoc """
  The product's world in a tier's template database (`testing/FR-1270`):
  each tenant state of the product module with one member of each actor
  kind, built once per template digest. `world: [product: Product, domains:
  [Accounts, Tenancy]]` of `LagrangeTestKit.start/1` builds it after the
  migrations, through the product module's own calls
  (`LagrangeTestKit.Scope`), which run in the building process with the
  application not started. A test reads it with `members/1` and writes in a
  tenant it creates: a write to a world's tenant fails in the database,
  naming the tenant and the write.
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.{Config, Database, Scope}

  @table "lagrange_test_world"
  @guard "lagrange_test_world_guard"
  @lock "lagrange_test_world"

  @type world :: [product: module(), domains: [module()]]
  @type member :: %{
          tenant_state: atom(),
          kind: atom(),
          tenant: String.t(),
          actor: String.t() | nil
        }

  @doc "The world's members in the database `repo` is on, in the product module's order."
  @spec members(module()) :: [member()]
  def members(repo) do
    for [state, kind, tenant, actor] <-
          query!(
            repo,
            "SELECT tenant_state, kind, tenant, actor FROM #{@table} ORDER BY position"
          ).rows do
      %{
        tenant_state: String.to_existing_atom(state),
        kind: String.to_existing_atom(kind),
        tenant: tenant,
        actor: actor
      }
    end
  end

  @doc """
  The digest of a world, or `nil` for none: the product module, and the
  domains and resources its accounts and tenancy live in. The migrations are
  the template's own files.
  """
  @spec digest(world() | nil) :: String.t() | nil
  def digest(nil), do: nil

  def digest(world) do
    [product(world) | Enum.flat_map(domains(world), &[&1 | resources(&1)])]
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(&[inspect(&1), 0, source(&1), 0])
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  @doc "`build`, a template's builder, followed by the world; `build` itself without a world."
  @spec building((String.t() -> term()), [module()], world() | nil) :: (String.t() -> :ok)
  def building(build, _repos, nil), do: build

  def building(build, repos, world) do
    fn url ->
      build.(url)
      as_repos(repos, login(url), fn -> ensure!(hd(repos), world) end)
    end
  end

  @doc "Builds the world in the database `repo` is on, unless it holds this digest."
  @spec ensure!(module(), world()) :: :ok
  def ensure!(repo, world) do
    digest = digest(world)

    repo.checkout(
      fn ->
        query!(repo, "SELECT pg_advisory_lock(hashtext($1))", [@lock])

        try do
          if built(repo) != digest, do: build!(repo, world, digest)
        after
          query!(repo, "SELECT pg_advisory_unlock(hashtext($1))", [@lock])
        end
      end,
      timeout: :infinity
    )

    :ok
  end

  @doc false
  @spec restore!() :: :ok
  def restore! do
    case Config.get_env(:lagrange_test_kit, __MODULE__) do
      nil ->
        :ok

      {[repo | _] = repos, world} ->
        config =
          repo.config()
          |> Keyword.take([:hostname, :port, :database, :username, :password])
          |> Keyword.merge(Database.owner() || [])

        as_repos(repos, config, fn -> ensure!(repo, world) end)
    end
  end

  @doc false
  @spec as_repos([module()], keyword(), (-> result)) :: result when result: term()
  def as_repos(repos, config, fun) do
    {:ok, _started} = Application.ensure_all_started([:ash, :ecto_sql, :postgrex])

    started =
      for repo <- repos do
        options = [name: nil, pool: DBConnection.ConnectionPool, pool_size: 2]
        {:ok, pid} = repo.start_link(Keyword.merge(config, options))
        {repo, pid, repo.put_dynamic_repo(pid)}
      end

    try do
      fun.()
    after
      for {repo, pid, before} <- started do
        repo.put_dynamic_repo(before)
        Supervisor.stop(pid)
      end
    end
  end

  @doc false
  @spec login(String.t()) :: keyword()
  def login(url) do
    url
    |> Ecto.Repo.Supervisor.parse_url()
    |> Keyword.take([:hostname, :port, :database, :username, :password])
  end

  defp built(repo) do
    with [[name]] when is_binary(name) <-
           query!(repo, "SELECT to_regclass('#{@table}')::text").rows,
         [[digest]] <- query!(repo, "SELECT digest FROM #{@table} LIMIT 1").rows do
      digest
    else
      _none -> nil
    end
  end

  defp build!(repo, world, digest) do
    query!(repo, """
    CREATE TABLE IF NOT EXISTS #{@table} (position integer NOT NULL, digest text NOT NULL,
      tenant_state text NOT NULL, kind text NOT NULL, tenant text NOT NULL, actor text)
    """)

    members = populate(product(world))

    query!(repo, "DELETE FROM #{@table}")

    for {{state, scope}, position} <- Enum.with_index(members) do
      query!(repo, "INSERT INTO #{@table} VALUES ($1, $2, $3, $4, $5, $6)", [
        position,
        digest,
        to_string(state),
        to_string(scope.kind),
        tenant_id(scope),
        id(scope.actor)
      ])
    end

    guard!(repo, world, members)
  end

  defp populate(product) do
    for state <- product.tenant_states(),
        tenant = product.tenant_state(product.tenant([]), state),
        kind <- product.actor_kinds(),
        do: {state, Scope.build(product, kind, tenant)}
  end

  defp guard!(repo, world, members) do
    query!(repo, """
    CREATE OR REPLACE FUNCTION #{@guard}() RETURNS trigger LANGUAGE plpgsql AS $$
    DECLARE written text;
    BEGIN
      IF TG_OP <> 'INSERT' THEN written := to_jsonb(OLD) ->> TG_ARGV[0]; END IF;
      IF written IS NULL OR NOT written = ANY (string_to_array(TG_ARGV[1], ',')) THEN
        written := to_jsonb(NEW) ->> TG_ARGV[0];
      END IF;
      RAISE EXCEPTION 'the world''s tenant % is read-only to a test: % on % (testing/FR-1270)',
        written, TG_OP, TG_TABLE_NAME;
    END $$
    """)

    ids = members |> Enum.map(fn {_state, scope} -> tenant_id(scope) end) |> Enum.uniq()
    Enum.each(guarded(repo, world, members), &guard_table!(repo, &1, ids))
  end

  defp guard_table!(repo, {table, column}, ids) do
    list = Enum.map_join(ids, ", ", &"'#{escape(&1)}'")
    call = "EXECUTE FUNCTION #{@guard}('#{column}', '#{escape(Enum.join(ids, ","))}')"
    held = fn row -> ~s|#{row}."#{column}"::text IN (#{list})| end

    for {event, condition} <- [
          {"insert", held.("NEW")},
          {"update", held.("OLD") <> " OR " <> held.("NEW")},
          {"delete", held.("OLD")}
        ] do
      query!(repo, """
      CREATE OR REPLACE TRIGGER #{@guard}_#{column}_#{event} BEFORE #{event} ON "#{table}"
      FOR EACH ROW WHEN (#{condition}) #{call}
      """)
    end
  end

  # The kit's tenant columns, each world resource's own tenant attribute, and
  # the tenant's own row.
  defp guarded(repo, world, members) do
    tenanted =
      for domain <- domains(world),
          resource <- resources(domain),
          table = table(resource),
          column = Ash.Resource.Info.multitenancy_attribute(resource),
          do: {table, to_string(column)}

    tenants =
      for {_state, %{tenant: %{__meta__: %{source: source}}}} <- members, do: {source, "id"}

    Enum.filter(
      Enum.uniq(
        tenanted ++ tenants ++ Database.tenant_tables(repo) ++ [{Database.tenant_table(), "id"}]
      ),
      &plain_table?(repo, &1)
    )
  end

  defp plain_table?(repo, {table, column}) do
    query!(
      repo,
      """
      SELECT 1 FROM pg_class c JOIN pg_attribute a ON a.attrelid = c.oid
      WHERE c.oid = to_regclass(quote_ident($1)) AND c.relkind IN ('r', 'p')
        AND NOT c.relispartition AND a.attname = $2 AND NOT a.attisdropped
      """,
      [table, column]
    ).rows != []
  end

  defp table(resource), do: Spark.Dsl.Extension.get_opt(resource, [:postgres], :table, nil)

  defp resources(domain), do: Ash.Domain.Info.resources(domain)

  defp product(world), do: Keyword.fetch!(world, :product)

  defp domains(world) do
    case world[:domains] do
      [_ | _] = domains ->
        domains

      _none ->
        raise ArgumentError,
              "world: name the accounts and tenancy domains as domains: [...], " <>
                "since a change to their resources rebuilds the template"
    end
  end

  # The file's contents, the same in every checkout; a module of no file, its
  # compiled code.
  defp source(module) do
    with path when path != nil <- module.module_info(:compile)[:source],
         {:ok, contents} <- File.read(path) do
      contents
    else
      _none -> module.module_info(:md5)
    end
  end

  defp tenant_id(scope), do: scope |> Scope.tenant_of() |> id()

  defp id(nil), do: nil
  defp id(%{id: id}), do: to_string(id)
  defp id(id) when is_binary(id) or is_integer(id) or is_atom(id), do: to_string(id)
  defp id(_other), do: nil

  defp escape(text), do: String.replace(text, "'", "''")

  defp query!(repo, sql, params \\ []),
    do: repo.query!(sql, params, timeout: :infinity)
end
