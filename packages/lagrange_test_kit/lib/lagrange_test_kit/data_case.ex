defmodule LagrangeTestKit.DataCase do
  @moduledoc """
  The one data case core (`testing/FR-030`): sandbox taken on the first query
  (`testing/FR-061`), owner record (`testing/FR-029`),
  `:real_schemas` sweep, `:committing` connection outside the sandbox
  (`testing/FR-083`), idle-database count and shares claim. `use` takes `repo:`, a module or a `{module, function}` answering one at run time (without it, the case opens only the owner record),
  `keep_tables:`, `prepare:` (before the sandbox), `bind:` (after it),
  `context:` (a `{module, function}` whose map the test receives) and `scope:`
  (a product module, `LagrangeTestKit.Scope`). With `imports: true`, the default, the case imports the kit's surface into each
  test module; a case with its own `using` block passes `imports: false`.
  Every option is also read from `config :lagrange_test_kit, LagrangeTestKit.DataCase` (and, for the conn case,
  `LagrangeTestKit.ConnCase`) with `Application.compile_env/3` (`testing/FR-1619`); an option given to `use`
  wins, an unknown config key fails the compile. `import:` lists the modules each test module imports and
  `use:` the modules, or `{module, argument}` pairs, it uses. A test module may `use` this case directly:
  it needs no case module of its own.
  A test needing a scratch directory tags itself `@tag tmp_dir: Gatehouse.Tests.TmpDir.run()` and reads the
  `tmp_dir` key of its context.

  A test module that passes no `async:` runs async; one that opts out says
  `async: false, reason: "..."`, and one tagged with a tag of
  `tests: [serial_tags:]` runs serially whatever it passes (`testing/FR-1098`).
  """
  @moduledoc tier: :extension

  alias Ecto.Adapters.SQL

  @tables "SELECT tablename FROM pg_tables WHERE schemaname = 'public'"
  @schemas "SELECT nspname FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'"

  @case_keys [:repo, :keep_tables, :prepare, :bind, :context, :scope, :imports, :import, :use]

  @doc false
  def case_keys, do: @case_keys

  @exunit_keys [:async, :register, :reason, :parameterize]

  defmacro __using__(opts) do
    LagrangeTestKit.Switch.check!()
    {exunit, opts} = resolve(opts, __CALLER__, [{LagrangeTestKit.DataCase, @case_keys}])
    escaped = Macro.escape([core: LagrangeTestKit.DataCase] ++ opts)
    surface = surface(opts, &imports/0)

    main =
      quote do
        use ExUnit.Case, unquote(exunit)
        @before_compile LagrangeTestKit.DataCase
        require LagrangeTestKit.DataCase
        LagrangeTestKit.DataCase.__template__()
        alias LagrangeTestKit.DataCase, as: Core
        @data_case unquote(escaped)
        def __data_case__, do: @data_case

        setup_all tags do
          Process.put(Core, tags)
          LagrangeTestKit.Shares.claim_tags(tags)
        end

        unquote(using_block(surface))

        setup tags do
          if @data_case[:repo] do
            setup_sandbox(tags)
            LagrangeTestKit.IdleDb.track(tags)
          else
            Core.start_owner(tags)
          end

          Core.call(@data_case[:bind], tags)
          scope = Core.scope(@data_case[:scope], tags)
          {:ok, Map.merge(scope, Map.new(Core.context(@data_case[:context], tags)))}
        end

        def setup_sandbox(tags), do: Core.setup_sandbox(tags, @data_case)
        def sweep!, do: Core.sweep!(@data_case)
        def errors_on(changeset), do: Core.errors_on(changeset)
      end

    quote do
      unquote(main)
      unquote(surface)
    end
  end

  @doc false
  # A case with no surface to import leaves `using` to the module's own block.
  def using_block({:__block__, [], []}), do: nil

  def using_block(surface) do
    quote do
      using do
        unquote(Macro.escape(surface))
      end
    end
  end

  @doc false
  # The options of a case module (`testing/FR-1619`): the config of each of `modules` under
  # `config :lagrange_test_kit`, read at compile time, then the `use` options over it. Returns the
  # options ExUnit takes (async by default) and the case's own. A config key the case does not
  # know fails the compile.
  def resolve(use_opts, env, sources) do
    {use_opts, _binding} = Code.eval_quoted(use_opts, [], env)

    config =
      Enum.reduce(sources, [], fn {module, known}, config ->
        found = Application.compile_env(env, :lagrange_test_kit, module, [])

        case Keyword.keys(found) -- known do
          [] ->
            Keyword.merge(config, found)

          unknown ->
            raise CompileError,
              file: env.file,
              line: env.line,
              description:
                "unknown key #{Enum.map_join(unknown, ", ", &"#{&1}:")} in " <>
                  "`config :lagrange_test_kit, #{inspect(module)}`; the known keys are " <>
                  Enum.map_join(known, ", ", &"#{&1}:")
        end
      end)

    {exunit, case_opts} = Keyword.split(Keyword.merge(config, use_opts), @exunit_keys)
    {Keyword.put_new(exunit, :async, true), case_opts}
  end

  @doc false
  # What a test module of this case imports and uses: the kit's surface, then the modules of
  # `import:` and `use:`. `kit_surface` returns the case's own import lines.
  def surface(opts, kit_surface) do
    kit = if Keyword.get(opts, :imports, true), do: [kit_surface.()], else: []

    imported =
      for module <- List.wrap(opts[:import]),
          do: quote(do: import(unquote(module)))

    used =
      for entry <- List.wrap(opts[:use]) do
        case entry do
          {module, arg} -> quote(do: use(unquote(module), unquote(Macro.escape(arg))))
          module -> quote(do: use(unquote(module)))
        end
      end

    {:__block__, [], kit ++ imported ++ used}
  end

  @doc false
  defmacro __template__ do
    quote do
      import LagrangeTestKit.DataCase, only: [using: 1, using: 2]
      defmacro __using__(opts), do: LagrangeTestKit.DataCase.proxy(__MODULE__, opts)
      defoverridable __using__: 1
    end
  end

  @doc false
  defmacro using(var \\ quote(do: _), do: block) do
    quote do
      defmacro __using__(unquote(var) = opts) do
        parent = LagrangeTestKit.DataCase.proxy(__MODULE__, opts)
        result = unquote(block)
        {:__block__, [], [parent, result]}
      end
    end
  end

  @doc false
  def proxy(module, opts) do
    opts = Keyword.put_new(opts, :async, true)

    quote do
      @before_compile LagrangeTestKit.DataCase
      unquote(ExUnit.CaseTemplate.__proxy__(module, opts))
    end
  end

  @doc false
  defmacro __before_compile__(%{module: module}) do
    serial = LagrangeTestKit.Tiers.serial_tags()

    if module |> Module.get_attribute(:moduletag, []) |> Enum.any?(&serial?(&1, serial)) do
      opts = Module.get_attribute(module, :ex_unit_module, [])
      Module.put_attribute(module, :ex_unit_module, Keyword.put(opts, :async, false))
    end

    nil
  end

  defp serial?(tag, serial) when is_atom(tag), do: tag in serial
  defp serial?({tag, value}, serial), do: value not in [nil, false] and tag in serial

  defp serial?(tags, serial) when is_list(tags) or is_map(tags),
    do: Enum.any?(tags, &serial?(&1, serial))

  defp serial?(_tag, _serial), do: false

  @doc false
  def imports do
    quote do
      @before_compile LagrangeTestKit.Shares
      import LagrangeTestKit.Config, only: [with_config: 2, without_config: 2]
      import LagrangeTestKit.Env, only: [with_env: 1]
      import LagrangeTestKit.Clock, only: [freeze: 0, freeze: 1, advance: 1]
      import LagrangeTestKit.Events
      import LagrangeTestKit.Ports, only: [stub_port: 2, expect_port: 3]
      import LagrangeTestKit.Seed, only: [seed!: 1, seed!: 2, seed!: 3]
    end
  end

  @doc false
  def call(nil, _tags), do: :ok
  def call({module, function}, tags), do: apply(module, function, [tags])

  @doc false
  def context(nil, _tags), do: %{}
  def context({module, function}, tags), do: apply(module, function, [tags])

  @doc false
  def scope(nil, _tags), do: %{}
  def scope(product, tags), do: LagrangeTestKit.Scope.context(tags, product)

  defp repo({module, function}), do: apply(module, function, [])
  defp repo(repo), do: repo

  @doc "The sandbox for one test under a using module's `__data_case__/0`."
  def setup_sandbox(tags, config) do
    config = Keyword.update!(config, :repo, &repo/1)
    repo = config[:repo]
    call(config[:prepare], tags)

    cond do
      world = tags[:lagrange_world] ->
        LagrangeTestKit.Fixtures.enter(world)

      tags[:real_schemas] ->
        if tags[:async], do: raise("`:real_schemas` needs `async: false`")
        SQL.Sandbox.mode(repo, :auto)
        if !:persistent_term.get({__MODULE__, repo}, false), do: sweep!(config)

        ExUnit.Callbacks.on_exit(fn ->
          sweep!(config)
          SQL.Sandbox.mode(repo, :manual)
        end)

      tags[:committing] ->
        :ok = SQL.Sandbox.checkout(repo, sandbox: false)
        LagrangeTestKit.Database.committing_jobs(repo)

      true ->
        pid = LagrangeTestKit.LazyOwner.start!(repo, shared: not tags[:async])

        ExUnit.Callbacks.on_exit(fn ->
          unless tags[:async], do: SQL.Sandbox.mode(repo, :manual)
          SQL.Sandbox.stop_owner(pid)
        end)
    end

    start_owner(tags)
  end

  defdelegate start_owner(tags), to: LagrangeTestKit.Owner, as: :start

  @doc """
  Truncates every public table that holds a row, but `schema_migrations` and the kept ones,
  as the owner when the kit's config names two roles (`testing/FR-1182`).
  """
  def sweep!(config) do
    repo = config[:repo]
    keep = ["schema_migrations" | config[:keep_tables] || []]

    dirty =
      for [table] <- SQL.query!(repo, @tables, []).rows,
          table not in keep,
          SQL.query!(repo, ~s|SELECT EXISTS (SELECT 1 FROM "#{table}")|, []).rows == [[true]],
          do: ~s("#{table}")

    truncate = "TRUNCATE TABLE #{Enum.join(dirty, ", ")} RESTART IDENTITY CASCADE"

    if dirty != [] do
      LagrangeTestKit.Database.owner_query!(repo, truncate)
      LagrangeTestKit.World.restore!()
    end

    :persistent_term.put({__MODULE__, repo}, true)
    refute_tenant_schemas!(repo)
  rescue
    error in Postgrex.Error ->
      unless error.postgres[:code] == :undefined_table, do: reraise(error, __STACKTRACE__)
      sweep!(config)
  end

  @doc "Fails the run if any `tenant_*` schema exists on `repo` (`tenancy/FR-001`)."
  def refute_tenant_schemas!(repo) do
    rows = SQL.query!(repo, @schemas, []).rows
    rows == [] or raise "a `:real_schemas` test left tenant schemas: #{inspect(rows)}"
    :ok
  end

  @doc "Changeset errors as a map of messages."
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
