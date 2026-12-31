defmodule LagrangeTestKit do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  The test kit for an application on `lagrange_app` (`testing/FR-055`), whose
  public surface is `surface/0`; anything else is internal. A product's suite
  starts with `start_platform/1` under `test --no-start`; a package with no
  product starts with `start/1`. A suite's start
  (`testing/FR-031`): `start/1` excludes each tier the suite
  does not name or whose switch or probe is off, refuses a tag that looks
  like a tier no registry declares, and runs the shared start-up. A step
  whose module the suite does not load is skipped.
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.{Database, Tiers, World}

  @standalone Lagrange.Platform.Standalone
  @suite Lagrange.Platform.Suite
  @compile {:no_warn_undefined,
            [
              @standalone,
              @suite,
              Gatehouse.Tests.Recorder,
              Ecto.Adapters.SQL.Sandbox
            ]}

  @surface [
    %{
      entry: {LagrangeTestKit, :start_platform, 1},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/examples/start_platform_test.exs"
    },
    %{
      entry: {:use, LagrangeTestKit.DataCase},
      practice: "owner-per-test",
      replaces: [:sandbox, :sync_no_reason],
      example: "test/examples/data_case_test.exs"
    },
    %{
      entry: {:use, LagrangeTestKit.Shares},
      practice: "owner-per-test",
      replaces: [:sync_no_reason],
      example: "test/examples/shares_test.exs"
    },
    %{
      entry: {:use, LagrangeTestKit.ConnCase},
      practice: "lowest-layer",
      replaces: [:sandbox, :sync_no_reason],
      example: "test/examples/conn_case_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Database, :committing_tenant, 2},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/examples/committing_tenant_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Database, :committed, 3},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/examples/committing_tenant_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Database, :delete_tenant!, 2},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/examples/committing_tenant_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Database, :tenant_table, 0},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/examples/tenant_table_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Config, :with_config, 2},
      practice: "explicit-collaborators",
      replaces: [:put_env],
      example: "test/examples/with_config_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Config, :without_config, 2},
      practice: "explicit-collaborators",
      replaces: [:put_env],
      example: "test/examples/with_config_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Load, :exunit, 1},
      practice: "wait-on-events",
      replaces: [:sleep],
      example: "test/lagrange_test_kit/load_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Load, :repo, 1},
      practice: "wait-on-events",
      replaces: [:sleep],
      example: "test/lagrange_test_kit/load_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Property, :runs, 0},
      practice: "declared-tiers",
      replaces: [],
      example: "test/lagrange_test_kit/property_tier_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Property, :deadline, 1},
      practice: "declared-tiers",
      replaces: [],
      example: "test/lagrange_test_kit/property_tier_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Owner, :allow, 2},
      practice: "explicit-collaborators",
      replaces: [:put_env],
      example: "test/lagrange_test_kit/owner_allow_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Env, :with_env, 1},
      practice: "explicit-environment",
      replaces: [:os_env],
      example: "test/examples/with_env_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Clock, :freeze, 1},
      practice: "a-clock-you-move",
      replaces: [:wall_clock, :sleep],
      example: "test/examples/clock_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Clock, :advance, 1},
      practice: "a-clock-you-move",
      replaces: [:wall_clock, :sleep],
      example: "test/examples/clock_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Events, :listen, 1},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Events, :assert_event, 2},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Events, :refute_event, 2},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Queries, :own_count, 3},
      practice: "owner-per-test",
      replaces: [:unscoped_count],
      example: "test/examples/own_count_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Queries, :written_here, 0},
      practice: "owner-per-test",
      replaces: [],
      example: "test/examples/own_count_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Queries, :capture_queries, 2},
      practice: "wait-on-events",
      replaces: [],
      example: "test/examples/queries_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Queries, :trace_queries, 2},
      practice: "wait-on-events",
      replaces: [],
      example: "test/examples/queries_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Ports, :stub_port, 2},
      practice: "explicit-collaborators",
      replaces: [:process_internals, :put_env],
      example: "test/examples/ports_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Ports, :expect_port, 3},
      practice: "explicit-collaborators",
      replaces: [:process_internals, :put_env],
      example: "test/examples/ports_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Seed, :seed!, 3},
      practice: "seed-state-directly",
      replaces: [],
      example: "test/examples/seed_test.exs"
    },
    %{
      entry: {LagrangeTestKit.TenantIsolation, :assert_isolated, 2},
      practice: "lowest-layer",
      replaces: [],
      example: "test/examples/tenant_isolation_test.exs"
    },
    %{
      entry: {LagrangeTestKit.TenantIsolation, :assert_tenant_required, 2},
      practice: "lowest-layer",
      replaces: [],
      example: "test/examples/tenant_required_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Refusals, :assert_forbidden, 1},
      practice: "lowest-layer",
      replaces: [],
      example: "test/lagrange_test_kit/refusals_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Refusals, :assert_invalid, 2},
      practice: "lowest-layer",
      replaces: [],
      example: "test/lagrange_test_kit/refusals_test.exs"
    },
    %{
      entry: {LagrangeTestKit, :start, 0},
      practice: "owner-per-test",
      replaces: [:sandbox],
      example: "test/lagrange_test_kit/start_config_test.exs"
    },
    %{
      entry: {Mix.Tasks.LagrangeTestKit.Fold, :run, 1},
      practice: "lowest-layer",
      replaces: [],
      example: "test/mix/tasks/lagrange_test_kit.fold_test.exs"
    },
    %{
      entry: {Mix.Tasks.LagrangeTestKit.HandLines, :run, 1},
      practice: "declared-tiers",
      replaces: [],
      example: "test/mix/tasks/hand_lines_test.exs"
    },
    %{
      entry: {:tag, :quarantine},
      doc: LagrangeTestKit.Tiers,
      practice: "quarantine-with-an-owner",
      replaces: [],
      example: "test/examples/quarantine_test.exs"
    },
    %{
      entry: {LagrangeTestKit.ConnCase, :as_owner, 2},
      practice: "lowest-layer",
      replaces: [],
      example: "test/examples/as_owner_test.exs"
    },
    %{
      entry: {:tag, :tmp_dir},
      doc: LagrangeTestKit.DataCase,
      practice: "lifecycle-in-the-test",
      replaces: [:tmp_dir],
      example: "test/examples/tmp_dir_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Fixtures, :once, 2},
      practice: "lifecycle-in-the-test",
      replaces: [:setup_rebuilds],
      example: "test/examples/fixtures_once_test.exs"
    },
    %{
      entry: {LagrangeTestKit, :start, 1},
      practice: "declared-tiers",
      replaces: [],
      example: "test/test_helper.exs"
    },
    %{
      entry: {LagrangeTestKit, :objects_env, 1},
      practice: "hermetic",
      replaces: [],
      example: "test/examples/objects_env_test.exs"
    }
  ]

  @doc """
  The kit's public surface (`testing/FR-055`): one row per entry, naming the
  entry (`{module, function, arity}`, `{:use, module}` or `{:tag, tag}`), the
  practice it serves (an anchor in the framework's testing practices), the
  hygiene rules it replaces and its example test.
  """
  @spec surface() :: [map()]
  def surface, do: @surface

  @doc """
  Starts ExUnit for a suite from `config :lagrange_test_kit, LagrangeTestKit` (`testing/FR-1620`):
  `start/1` over that list, so a product's `test/test_helper.exs` is this one call and its settings
  sit in `config/test.exs`.

  After `start/1` it mounts the derived suites of the app's `ash_domains` (`LagrangeTestKit.Mounted`, `testing/FR-1621`)
  unless the config says `derived: false`; `app:` names the app when it is not the Mix project's.
  """
  @spec start() :: :ok
  def start do
    opts = Application.get_env(:lagrange_test_kit, LagrangeTestKit, [])
    mount = mount_options(opts)
    result = start(opts)
    mount_derived(mount)
    result
  end

  # What the mount reads from the section (`LagrangeTestKit.Mounted.mount!/1`) and what `start/1`
  # reads: a key of neither is a typo the run would otherwise ignore. `reason:` is the comment
  # a `domains:` or `derived:` line carries; the mount hands it to the run's report.
  @mount_keys [
    :derived,
    :app,
    :domains,
    :matrix_skip,
    :domain_skip,
    :derive,
    :lock,
    :product,
    :files,
    :reason
  ]
  @start_keys [
    :repos,
    :tiers,
    :probes,
    :exunit,
    :reaper,
    :sweeper,
    :guard,
    :watchdog,
    :storage,
    :after,
    :objects,
    :sandbox,
    :migrations,
    :template,
    :build,
    :world,
    :roles,
    :shares
  ]

  @doc false
  @spec mount_options(keyword()) :: keyword()
  def mount_options(opts) do
    case Keyword.keys(opts) -- (@mount_keys ++ @start_keys) do
      [] ->
        Keyword.take(opts, @mount_keys)

      unknown ->
        raise ArgumentError,
              "config :lagrange_test_kit, LagrangeTestKit has no option " <>
                Enum.map_join(Enum.uniq(unknown), ", ", &inspect/1) <>
                "; the mount reads " <>
                Enum.map_join(@mount_keys, ", ", &inspect/1) <>
                " and `start/1` reads " <> Enum.map_join(@start_keys, ", ", &inspect/1)
    end
  end

  # A gate lane that names test files runs only those: the derived suites are not part of its
  # selection, and their tests, defined by the helper, would pass with no record
  # (`Gatehouse.Tests.Lanes.recorded/2` sets the variable). Full runs mount them.
  defp mount_derived(mount) do
    if mount?(), do: LagrangeTestKit.Mounted.mount!(mount)
  end

  # The switch is addressed to this run alone. It moves from the OS environment into the kit's
  # own, so a fixture product a test of this run starts in a child VM mounts its derived suites
  # instead of inheriting the lane's selection and running none. It holds only on a run that names
  # test files, the lanes `recorded/2` gives it to: on any other run the derived suites are the
  # selection, so the switch set by hand would leave it empty with no word of why.
  defp mount? do
    case System.get_env("LAGRANGE_TEST_KIT_MOUNT") do
      "0" ->
        System.delete_env("LAGRANGE_TEST_KIT_MOUNT")
        mount_off(System.argv())

      _other ->
        not Application.get_env(:lagrange_test_kit, :mount_off, false)
    end
  end

  defp mount_off(argv) do
    if Enum.any?(argv, &(&1 =~ ~r/\.exs(:\d+)*$/)) do
      Application.put_env(:lagrange_test_kit, :mount_off, true)
      if only_derived?(argv), do: ExUnit.after_suite(&say_none_ran/1)
      false
    else
      IO.puts(
        "LAGRANGE_TEST_KIT_MOUNT=0 is ignored: the run names no test file, so the derived " <>
          "suites are part of its selection (`Gatehouse.Tests.Lanes.recorded/2` sets it only " <>
          "for a lane that names test files)"
      )

      not Application.get_env(:lagrange_test_kit, :mount_off, false)
    end
  end

  defp only_derived?(["--only", "derived" <> _rest | _rest_args]), do: true
  defp only_derived?(["--only=derived" <> _rest | _rest_args]), do: true
  defp only_derived?([_arg | rest]), do: only_derived?(rest)
  defp only_derived?([]), do: false

  # Mix fails a `--only` run that executes no test, without saying why; this names the cause.
  defp say_none_ran(result) do
    ran = result.total - Map.get(result, :excluded, 0) - Map.get(result, :skipped, 0)

    if ran == 0 do
      IO.puts(
        "\nThe run selects only derived tests and ran no test: LAGRANGE_TEST_KIT_MOUNT=0 " <>
          "turned the derived suites off, so only derived tests in the named files could run. " <>
          "Unset it, or name the files that hold derived suites."
      )
    end
  end

  @doc """
  Starts ExUnit for a suite. Options: `repos:`, `tiers:` (the tags it may
  hold), `probes:` (a tag's probe replaced, `fn env -> boolean end`),
  `exunit:` (further `ExUnit.start/1` options), the suite's `reaper:`,
  `guard:` and `watchdog:` modules, `storage:` (`{app, key, root}`: the run
  writes under its own folder in `root`, `testing/FR-065`), `after:` (a
  zero-arity function run after the shared steps), `objects:` (`{app, key}`:
  the run writes to a bucket of its own, `testing/FR-086`) and `sandbox:` (the mode
  each repo's SQL sandbox takes after it, before the mutant loader).
  The ExUnit `:timeout` and `:assert_receive_timeout` are scaled by the host
  load (`LagrangeTestKit.Load`, `testing/FR-1485`), and a run over factor 1
  prints its factor.

  With `migrations:`, a list of migration directories, the kit gives the
  repos their database (`testing/FR-063`) before anything else and starts
  them: the server `DATABASE_URL` or `LAGRANGE_DB_HOST` names, migrated, or a
  run database cloned from a template on the test server and dropped after
  the suite. The template is named over those migrations and the `template:`
  files, and `build:`, given the template's URL, fills it in place of
  running the migrations. `world: [product: P, domains: [...]]` adds the product's
  world to it (`LagrangeTestKit.World`). `roles: [owner: o, app: a]`, or the same key of
  `config :lagrange_test_kit, LagrangeTestKit.Database`, builds the template as the
  owner and connects the repos as the application role (`testing/FR-1182`).

  Whatever the options, `start/1` first removes the `GIT_*` variables a git hook sets from the VM,
  sets ExUnit's `max_cases` to the first repo's `pool_size` unless the command line names
  `--max-cases` or `exunit:` does, starts the shares of `shares:` (`{name, capacity}` rows), else of
  `test/shares.exs` when that file exists, and makes the Mox mock of every port of
  `config :lagrange_test_kit, ports:` before the first test (`testing/FR-1620`).
  """
  @spec start(keyword()) :: :ok
  def start(opts) do
    mark(:helper)
    drop_git_variables()
    env = System.get_env()
    isolate_config()
    check_tags!(Path.wildcard("test/**/*_test.exs"))
    repos = Keyword.get(opts, :repos, [])
    if shares = shares(opts), do: start_shares(shares)
    LagrangeTestKit.Ports.mock_all!()
    if repos != [], do: LagrangeTestKit.Queries.listen(repos)
    closer = if migrations = opts[:migrations], do: start_database(repos, migrations, opts, env)
    mark(:database)
    if reaper = opts[:reaper], do: reap(reaper)
    excluded = exclusions(opts, env)
    banner(excluded)
    if guard = opts[:guard], do: install_guard(guard, repos, excluded)
    start_exunit(opts, excluded, repos)
    Mix.shell(LagrangeTestKit.Shell)
    after_start(opts, repos, closer, env)
    mark(:ready)
  end

  # The VM's uptime at a phase of the start, read by the `affected` step
  # (`testing/FR-1564`).
  defp mark(phase) do
    {uptime, _} = :erlang.statistics(:wall_clock)
    IO.puts("lagrange_test_kit phase #{phase} #{uptime}")
  end

  # A run reads no configuration of the machine it runs on: `XDG_CONFIG_HOME` is a
  # folder of its own, so a host profile, seats or hosts file under
  # `~/.config` never reaches a test. It goes with the VM (`deployment/FR-9361`).
  defp isolate_config do
    dir = Path.join(System.tmp_dir!(), "lagrange-test-config-#{System.os_time()}")
    File.mkdir_p!(dir)
    System.at_exit(fn _status -> File.rm_rf(dir) end)
    System.put_env("XDG_CONFIG_HOME", dir)
  end

  # The variables a git hook sets: without a reset, `git init` and the commits of a test's
  # temporary repository go into the real repository (`testing/FR-1620`).
  @git_variables ~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_PREFIX)

  defp drop_git_variables, do: Enum.each(@git_variables, &System.delete_env/1)

  # The first repo's pool, unless the command line names `--max-cases` (`testing/FR-1620`).
  defp max_cases(repos) do
    pool =
      with [repo | _] <- repos,
           false <- "--max-cases" in System.argv(),
           size when is_integer(size) <- repo_pool_size(repo),
           do: size,
           else: (_ -> nil)

    if pool, do: [max_cases: pool], else: []
  end

  defp repo_pool_size(repo) do
    repo.config()[:pool_size]
  rescue
    _ -> nil
  end

  # `shares:` names the resources of the shares server, `{name, capacity}`; without it, the
  # integer and machine capacities of `test/shares.exs` when that file exists.
  defp shares(opts) do
    cond do
      Process.whereis(LagrangeTestKit.Shares) -> nil
      opts[:shares] -> opts[:shares]
      File.regular?("test/shares.exs") -> shares_file("test/shares.exs")
      true -> nil
    end
  end

  defp shares_file(path) do
    for {name, capacity} <- path |> Code.eval_file() |> elem(0),
        is_integer(capacity) or match?({:machine, _}, capacity),
        do: {name, capacity}
  end

  defp start_shares(resources) do
    {:ok, _pid} = LagrangeTestKit.Shares.start_link(resources: resources)
    :ok
  end

  @doc """
  The object store a suite gives its product (`testing/FR-1581`), for a suite that
  starts ExUnit itself: the `LAGRANGE_OBJECTS_*` variables of `env` as the kit's
  store gives them (the store `env` names, the development store, else the
  `lagrange-test-garage` container), each connection key filled, and
  `LAGRANGE_OBJECTS_BUCKET` a bucket of this run's own, emptied and removed
  after the suite. Call it once per run, after `ExUnit.start/1`. When no bucket
  of its own can be made it names the shared bucket and says why once, as
  `start/1` with `objects:` does (`testing/FR-086`).
  """
  @spec objects_env(%{optional(String.t()) => String.t()}) :: %{String.t() => String.t()}
  def objects_env(env) do
    {vars, remove} = objects(env)
    if remove, do: ExUnit.after_suite(after_last_run(fn _ -> remove.() end))
    vars
  end

  @doc false
  @spec objects(map()) :: {%{String.t() => String.t()}, (-> :ok) | nil}
  def objects(env) do
    store_env = LagrangeTestKit.ObjectStore.env(env)
    {config, remove} = own_bucket(LagrangeTestKit.Bucket.connection([], store_env), store_env)

    vars =
      for {name, value} <- store_env,
          String.starts_with?(name, "LAGRANGE_OBJECTS_"),
          into: %{},
          do: {name, value}

    {Enum.into(config, vars, fn {key, value} ->
       {"LAGRANGE_OBJECTS_" <> String.upcase(to_string(key)), value}
     end), remove}
  end

  defp own_bucket(config, env) do
    case LagrangeTestKit.Bucket.provision(config, env) do
      {:ok, name} ->
        {Keyword.put(config, :bucket, name),
         fn -> LagrangeTestKit.Bucket.remove(name, config, env) end}

      {:fallback, reason} ->
        IO.puts(
          :stderr,
          "warning: no bucket of its own for this run (#{reason}); " <>
            "using #{config[:bucket]}, shared with other runs"
        )

        {config, nil}
    end
  end

  defp install_guard(guard, repos, excluded) do
    guard.install(
      hosts: Enum.flat_map(repos, &List.wrap(&1.config()[:hostname])),
      excluded: excluded
    )
  end

  defp start_exunit(opts, excluded, repos) do
    preload()

    formatters =
      [ExUnit.CLIFormatter | List.wrap(opts[:watchdog] || [])] ++ coverage_formatter()

    if LagrangeTestKit.Load.factor() > 1.0, do: IO.puts(LagrangeTestKit.Load.line())

    ([
       exclude: excluded,
       formatters: formatters,
       timeout: 180_000,
       assert_receive_timeout: 3_000
     ] ++
       max_cases(repos))
    |> Keyword.merge(Keyword.get(opts, :exunit, []))
    |> LagrangeTestKit.Load.exunit()
    |> ExUnit.start()
  end

  # The kit's coverage formatter, whenever the derived suites are loaded: every run prints, per
  # domain, what its derived suites could not check (`report-what-the-kit-could-not-check`). It
  # lives in `lagrange_resource`, which depends on this package, so it is named, not called.
  @coverage_formatter Lagrange.Examples.Formatter

  defp coverage_formatter,
    do: if(Code.ensure_loaded?(@coverage_formatter), do: [@coverage_formatter], else: [])

  # The steps after ExUnit starts: the suite's end hooks, the pool listeners, then the
  # suite's own `after:` and the sandbox mode, the mutant loader last.
  defp after_start(opts, repos, closer, env) do
    watchdog = opts[:watchdog]
    if closer, do: ExUnit.after_suite(after_last_run(closer))
    if storage = opts[:storage], do: use_storage(storage)
    if objects = opts[:objects], do: use_bucket(objects, env)
    if watchdog, do: ExUnit.after_suite(&watchdog.after_suite/1)
    if repos != [], do: LagrangeTestKit.IdleDb.attach(repos)
    if repos != [], do: LagrangeTestKit.PoolWaits.attach(repos)
    record()
    if fun = opts[:after], do: fun.()
    if mode = opts[:sandbox], do: Enum.each(repos, &Ecto.Adapters.SQL.Sandbox.mode(&1, mode))
    if mutant = env["GATEHOUSE_MUTANT"], do: Code.require_file(mutant)
    :ok
  end

  @doc """
  Starts a product's suite with one call (`testing/FR-920`): the database first, then the
  application with the platform's fakes. A product's `test` alias passes `--no-start`, so
  the application is still down when its helper calls this. Options: `product:`, every
  `start/1` option, and `config:`, `{app, key, value}` rows that replace a fake. The network
  guard and the watchdog are on unless `guard:` or `watchdog:` replaces one or is `false`.
  `reaper:` and `sweeper:` default to what the product's extensions name. `migrations:`
  defaults to the framework's and those of the apps of the product: its own, the project's and
  the umbrella's siblings the project depends on, wherever the helper runs from. When
  `config :lagrange_test_kit, LagrangeTestKit` is set, its rows join the options and the derived
  suites mount after the start as `start/0` mounts them (`testing/FR-1636`).
  """
  @spec start_platform(keyword()) :: :ok
  def start_platform(opts) do
    {product, opts} = Keyword.pop!(opts, :product)
    config = Application.get_env(:lagrange_test_kit, LagrangeTestKit, [])
    opts = Keyword.merge(config, opts)
    logger_and_database()

    migrations =
      Keyword.get_lazy(opts, :migrations, fn ->
        Enum.uniq(migration_paths() ++ product_migrations(product))
      end)

    prepared =
      @suite.prepare(
        product,
        Keyword.merge(opts,
          app: Mix.Project.config()[:app],
          migrations: migrations,
          deps: Mix.Project.deps_path(),
          roles:
            opts[:roles] ||
              LagrangeTestKit.Config.get_env(:lagrange_test_kit, Database, [])[:roles]
        )
      )

    {build_dir, build_args, build_env} = prepared[:build]

    result =
      start(
        [
          guard: LagrangeTestKit.NetworkGuard,
          watchdog: LagrangeTestKit.Watchdog,
          sandbox: :manual
        ]
        |> Keyword.merge(opts)
        |> Keyword.merge(prepared)
        |> Keyword.merge(
          migrations: migrations,
          build: Database.mix_build(build_dir, build_args, build_env),
          start_repos?: false
        )
      )

    # A helper whose package names no suite settings in `config :lagrange_test_kit, LagrangeTestKit`
    # (the starter product of `lagrange_kernel.install`) mounts none: the derived suites need that
    # config's `product:` or the engine's glue (`testing/FR-1636`).
    if config != [], do: mount_derived(opts)

    result
  end

  # ⚠️ The node has one code server: a module first called inside a test queues
  # behind every other test's first calls. Loading every module up front, in
  # parallel batches, costs seconds once and one batch's loader memory.
  # A module that cannot load fails where a test calls it, as it would without this.
  defp preload,
    do: suite_modules() |> Enum.chunk_every(200) |> Enum.each(&Code.ensure_all_loaded/1)

  # An application that is only loaded (credo, sbom, a tool of the gates) serves no test. Its
  # modules held memory in every test VM to the end of the run.
  @doc false
  @spec suite_modules() :: [module()]
  def suite_modules do
    for {app, _description, _version} <- Application.started_applications(),
        module <- Application.spec(app, :modules) || [],
        do: module
  end

  # ⚠️ `--no-start` stopped these, and a restarted Logger forgets `config :logger, level:`.
  defp logger_and_database do
    {:ok, _started} = Application.ensure_all_started([:logger, :ecto_sql, :postgrex])
    if level = Application.get_env(:logger, :level), do: Logger.configure(level: level)
  end

  @doc false
  @spec product_migrations(module()) :: [Path.t()]
  def product_migrations(product) do
    siblings = for dep <- Mix.Dep.cached(), dep.opts[:in_umbrella], do: dep.app

    apps =
      [Application.get_application(product), Mix.Project.config()[:app] | siblings]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    for app <- apps,
        path = Application.app_dir(app, "priv/repo/migrations"),
        File.dir?(path),
        do: path
  end

  @doc """
  The migrations of each loaded `lagrange_*` application, and the kernel's
  standalone host's when it is compiled and the product's assets point at its project,
  for `start/1`'s `migrations:` (`platform/FR-079`).
  """
  @spec migration_paths() :: [Path.t()]
  def migration_paths do
    apps =
      for {app, _description, _version} <- Application.loaded_applications(),
          String.starts_with?(Atom.to_string(app), "lagrange_"),
          path = Application.app_dir(app, "priv/repo/migrations"),
          File.dir?(path),
          do: path

    standalone =
      if Code.ensure_loaded?(@standalone) and @standalone.project_in_use?(),
        do: [@standalone.migrations_path()],
        else: []

    Enum.sort(apps) ++ standalone
  end

  @doc false
  @spec exclusions(keyword(), map()) :: [atom()]
  def exclusions(opts, env) do
    named = Keyword.get(opts, :tiers, [])
    probes = Map.new(Keyword.get(opts, :probes, []))

    for tier <- Tiers.all(),
        not (tier.tag in named and Tiers.on?(tier, env, probes)),
        do: tier.tag
  end

  @doc "Whether this run includes `tag`."
  @spec on?(atom()) :: boolean()
  def on?(tag), do: tag not in Keyword.get(ExUnit.configuration(), :exclude, [])

  @doc false
  @spec check_tags!([Path.t()]) :: :ok
  def check_tags!(paths) do
    declared = Enum.map(Tiers.tags(), &Atom.to_string/1)

    case for(
           path <- paths,
           tag <- tags(File.read!(path)),
           undeclared?(tag, declared),
           do: {path, tag}
         ) do
      [] ->
        :ok

      found ->
        raise ArgumentError, """
        #{Enum.map_join(found, "\n", fn {path, tag} -> "#{path}: :#{tag} is not a declared tier" end)}
        Declared tiers: #{Enum.map_join(declared, ", ", &":#{&1}")}
        Declare a tier in the tier file, `tests: [tiers:]` in .gatehouse.exs, default ops/tiers.exs (testing/FR-031).
        """
    end
  end

  defp tags(source) do
    for [_, rest] <-
          Regex.scan(~r/^[ \t]*@(?:moduletag|describetag|tag)[ \t]+([^\n]*)/m, source),
        tag <- tag_names(rest),
        uniq: true,
        do: tag
  end

  defp tag_names(":" <> rest), do: rest |> String.split(~r/[^\w]/, parts: 2) |> Enum.take(1)

  defp tag_names(rest),
    do: for([_, key] <- Regex.scan(~r/(\w+):[ \t]*true\b/, rest), do: key)

  defp undeclared?(tag, declared) do
    tag not in declared and
      (String.starts_with?(tag, "integration_") or
         Enum.any?(declared, &(String.jaro_distance(&1, tag) >= 0.9)))
  end

  defp use_bucket({app, key}, env) do
    store_env = LagrangeTestKit.ObjectStore.env(env)
    app_config = Application.get_env(app, key, [])

    # ⚠️ The app config, read before the container existed, names the development store; a
    # container the kit started takes its connection over.
    app_config =
      if store_env == env,
        do: app_config,
        else:
          Keyword.merge(
            app_config,
            Keyword.take(
              LagrangeTestKit.Bucket.connection([], store_env),
              [:endpoint, :access_key_id, :secret_access_key]
            )
          )

    env = store_env
    config = LagrangeTestKit.Bucket.connection(app_config, env)
    Application.put_env(app, key, config)
    {config, remove} = own_bucket(config, env)
    Application.put_env(app, key, config)
    if remove, do: ExUnit.after_suite(after_last_run(fn _ -> remove.() end))
  end

  defp use_storage({app, key, root}) do
    folder = LagrangeTestKit.Storage.provision(root)
    Application.put_env(app, key, Keyword.put(Application.get_env(app, key, []), :root, folder))
    ExUnit.after_suite(after_last_run(fn _ -> File.rm_rf(folder) end))
  end

  defp start_database(repos, migrations, opts, env) do
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])
    files = Enum.flat_map(migrations, &Path.wildcard(Path.join(&1, "*.exs")))
    world = use_world(opts[:world], repos)
    build = opts[:build] || (&migrate_into(repos, migrations, &1))
    name = to_string(Mix.Project.config()[:app])
    roles = use_roles(opts[:roles])

    case Database.open(env, name,
           template: files ++ List.wrap(opts[:template]),
           role: role(repos),
           world: World.digest(world),
           build: World.building(build, repos, world)
         ) do
      {:named, url} ->
        if env["DATABASE_URL"],
          do: repos |> Enum.reject(&running?/1) |> Enum.each(&point(&1, url))

        Enum.each(repos, &migrate_named(&1, migrations, opts))
        if world, do: World.restore!()
        nil

      {:run, run} ->
        for repo <- repos do
          point(repo, run.url, if(roles, do: roles.app, else: []))
          if opts[:start_repos?] != false, do: {:ok, _} = repo.start_link()
        end

        fn _ ->
          Logger.configure(level: :none)
          Database.close(run)
        end
    end
  end

  defp migrate_named(repo, migrations, opts) do
    running? = running?(repo)
    if not running?, do: _ = repo.__adapter__().storage_up(repo.config())
    {:ok, pid} = repo.start_link(name: nil, pool_size: 2)

    try do
      Ecto.Migrator.run(repo, migrations, :up, all: true, log: false, dynamic_repo: pid)
    after
      Supervisor.stop(pid)
    end

    if not running? and opts[:start_repos?] != false, do: {:ok, _} = repo.start_link()
  end

  defp running?(repo), do: is_pid(Process.whereis(repo))

  defp role([repo | _]), do: repo.config()[:username]
  defp role([]), do: nil

  defp use_world(nil, _repos), do: nil

  defp use_world(world, repos) do
    Application.put_env(:lagrange_test_kit, World, {repos, world})
    world
  end

  defp use_roles(nil),
    do: Database.roles(LagrangeTestKit.Config.get_env(:lagrange_test_kit, Database, [])[:roles])

  defp use_roles(roles) do
    config = Application.get_env(:lagrange_test_kit, Database, [])
    Application.put_env(:lagrange_test_kit, Database, Keyword.put(config, :roles, roles))
    Database.roles(roles)
  end

  defp after_last_run(closer) do
    repeats = ExUnit.configuration()[:repeat_until_failure] || 0
    runs = :counters.new(1, [])

    fn result ->
      :counters.add(runs, 1, 1)
      if result.failures > 0 or :counters.get(runs, 1) > repeats, do: closer.(result)
    end
  end

  defp migrate_into(repos, migrations, url) do
    for repo <- repos do
      config = Keyword.merge(repo.config(), Ecto.Repo.Supervisor.parse_url(url))
      _ = repo.__adapter__().storage_up(config)

      {:ok, pid} =
        repo.start_link(url: url, name: nil, pool: DBConnection.ConnectionPool, pool_size: 2)

      try do
        Ecto.Migrator.run(repo, migrations, :up, all: true, log: false, dynamic_repo: pid)
      after
        Supervisor.stop(pid)
      end
    end

    :ok
  end

  defp point(repo, url, login \\ []) do
    otp_app = repo.config()[:otp_app]
    config = Application.get_env(otp_app, repo, [])
    uri = URI.parse(url)
    %URI{host: host, port: port, path: "/" <> database} = uri

    settings =
      cond do
        config[:url] && login != [] ->
          [url: URI.to_string(%{uri | userinfo: "#{login[:username]}:#{login[:password]}"})]

        config[:url] ->
          [url: url]

        true ->
          [hostname: host, port: port, database: database] ++ Database.socket_opts(uri) ++ login
      end

    Application.put_env(otp_app, repo, Keyword.merge(config, settings))
  end

  defp reap(reaper) do
    case reaper.reap_stale!() do
      [] ->
        :ok

      reaped ->
        IO.puts(
          "\e[33mreaped #{length(reaped)} stale test sandbox container(s) left by an earlier run.\e[0m"
        )
    end
  end

  defp banner([]), do: :ok

  defp banner(excluded),
    do:
      IO.puts(
        "\e[33mskipping #{Enum.map_join(excluded, ", ", &":#{&1}")} tests -- tiers off in this run.\e[0m"
      )

  defp record do
    if Code.ensure_loaded?(Gatehouse.Tests.Recorder),
      do: Gatehouse.Tests.Recorder.attach(),
      else: :ok
  end
end
