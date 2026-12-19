if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Shares) do
  defmodule Lagrange.TestKit.GeneratedApp do
    @moduledoc """
    The one harness for a test of a generated app (`testing/FR-037`): it
    materializes a design, gives the tree this checkout's built dependencies
    and a database, and runs the tree's `mix test`, a workspace, its probe or
    its server. The app supplies the materializer and the database through
    `config :lagrange_engine, Lagrange.TestKit.GeneratedApp, glue:`, a module with
    `file_set/2`, `materialize/3`, `write_workspace/2`, `workspace/1`,
    `pin/1`, `open_store/1`, `close_store/1`, `plan/1`, `pages/1` and
    `probe_command/0`.
    """

    use Boundary, check: [in: false, out: false]
    @moduledoc tier: :extension

    import ExUnit.Assertions

    alias Lagrange.TestKit.GeneratedApp.DepsCache
    alias Lagrange.TestKit.GeneratedApp.Server

    @fill_page "<html><head><title>Shop</title></head><body><main><h1>Shop</h1></main></body></html>"
    @fill_backend """
    <html><head><title>Pantry</title></head><body><main data-component="Pantry"><ul>
    <li data-entity="Jar"><h3 data-field="label">Plum jam</h3></li>
    </ul></main></body></html>
    """

    @app "tasks"
    @build [:lagrange, :test_kit, :generated_app, :build]
    @test_deps ~w(phoenix_test lazy_html)
    @codegen ~S|mix run --no-deps-check --no-start -e 'Mix.Task.run("ash.codegen", ["contract"])' < /dev/null|
    @renders %{liveview: "live", live: "live", plain: "plain"}

    @doc """
    Defines `generated_app(opts)` in the test module: it materializes
    `opts[:html]`, serves it on its test port under the calling test's
    owner, and returns `%{url:, server:, os_pid:, root:}` once the app
    answers. Takes `blueprint:`, `features:`, `port:` and `html:`, merged
    over the options given to `use`.
    """
    defmacro __using__(opts) do
      quote do
        alias Lagrange.TestKit.GeneratedApp

        @generated_app unquote(opts)

        defp generated_app(extra), do: GeneratedApp.start!(Keyword.merge(@generated_app, extra))
      end
    end

    @doc false
    def glue,
      do:
        :lagrange_engine
        |> Lagrange.Config.get_env(__MODULE__, [])
        |> Keyword.get(:glue) ||
          raise(
            ArgumentError,
            "set config :lagrange_engine, #{inspect(__MODULE__)}, glue: <module>"
          )

    def app, do: @app

    @doc false
    def codegen, do: @codegen

    @doc false
    @spec start!(keyword()) :: %{
            url: String.t(),
            server: pid(),
            os_pid: pos_integer(),
            root: Path.t()
          }
    def start!(opts) do
      {html, opts} = Keyword.pop!(opts, :html)
      port = Keyword.get_lazy(opts, :port, &port/0)
      files = files!(html, Keyword.put(opts, :port, port))
      {:ok, server} = Server.start_link(files: files, port: port, carried: Lagrange.Owner.carry())
      Server.await!(server, :timer.minutes(15))
    end

    @doc "The file set `html` materializes to, on a blueprint or with materializer options."
    def files!(html, opts) when is_list(opts) do
      assert {:ok, files} = glue().file_set(html, materializer_opts(opts))
      files
    end

    def files!(html, blueprint), do: files!(html, blueprint, [])

    def files!(html, blueprint, opts), do: files!(html, [blueprint: blueprint] ++ opts)

    defp materializer_opts(opts) do
      {features, opts} = Keyword.pop(opts, :features)
      {blueprint, opts} = Keyword.pop(opts, :blueprint)

      opts
      |> Keyword.put_new(:app, @app)
      |> Keyword.put_new_lazy(:port, &port/0)
      |> blueprint(blueprint)
      |> features(features)
    end

    defp blueprint(opts, nil), do: opts
    defp blueprint(opts, slug) when is_binary(slug), do: [blueprint: slug] ++ opts

    defp blueprint(opts, render) when is_atom(render),
      do: Keyword.put_new(opts, :render, Map.fetch!(@renders, render))

    defp features(opts, nil), do: opts
    defp features(opts, features), do: Keyword.put(opts, :items, Enum.map(features, &to_string/1))

    defp port, do: 20_000 + :rand.uniform(20_000)

    @doc "The plan a file set carries, decoded."
    def plan(files),
      do: glue().plan(files[".lagrange/plan.json"] || Map.fetch!(files, ".axonn/plan.json"))

    @doc "The run's dependency cache for a file set's lockfile, filled when missing."
    def cache!(files) do
      dir = tmp("generated-deps")

      try do
        files
        |> Map.filter(fn {path, _} ->
          path in ["mix.exs", "mix.lock"] or String.starts_with?(path, "vendor/")
        end)
        |> write_tree(dir)

        with_test_deps(dir)
        cached!(dir)
      after
        File.rm_rf!(dir)
      end
    end

    @doc "Fills the run's cache for the lockfiles a page and a backend design render to."
    def fill_cache! do
      for html <- [@fill_page, @fill_backend], do: cache!(files!(html, :liveview))
    end

    defp cached!(dir) do
      case DepsCache.ensure(dir) do
        {:error, message} -> raise message
        {_state, cache} -> cache
      end
    end

    @doc """
    Writes a file set with `tests` (`path => source`) added and runs the
    tree's suite. Takes the set, or `html` and a blueprint. Returns
    `{output, status, results}`.
    """
    def run!(files) when is_map(files), do: run!(files, %{}, [])

    def run!(files, tests) when is_map(files), do: run!(files, tests, [])

    def run!(files, tests, opts) when is_map(files), do: suite!(files, tests, opts, true)

    def run!(html, blueprint, tests) when is_binary(html), do: run!(html, blueprint, tests, [])

    def run!(html, blueprint, tests, opts) when is_binary(html) do
      files = files!(html, blueprint)
      suite!(Map.merge(files, Keyword.get(opts, :files, %{})), tests, opts, false)
    end

    defp suite!(files, tests, opts, pin?) do
      dir = tmp("generated-app")

      with_store(
        fn store_env ->
          files
          |> Map.put_new("test/test_helper.exs", test_helper())
          |> Map.merge(tests)
          |> recording()
          |> write_tree(dir)

          if pin?, do: glue().pin(dir)
          with_test_deps(dir)

          case dependencies!(dir, opts) do
            {fetched, 0, deps_env} ->
              env = [{"MIX_ENV", "test"} | deps_env] ++ store_env ++ Keyword.get(opts, :env, [])

              case codegen(dir, env) do
                {generated, 0} ->
                  {output, status} = shell(dir, env, "mix test --no-deps-check")
                  {fetched <> generated <> output, status, results(dir)}

                {output, status} ->
                  {fetched <> output, status, %{}}
              end

            {fetched, status, _env} ->
              {fetched, status, %{}}
          end
        end,
        fn -> File.rm_rf!(dir) end
      )
    end

    @doc """
    Materializes `html` on `blueprint`, applies `opts[:edit]` to the set,
    migrates and seeds its database, and runs the app's probe. Returns
    `{stdout, status}`.
    """
    def probe!(html, blueprint), do: probe!(html, blueprint, [])

    def probe!(html, blueprint, opts) do
      pages = Keyword.get_lazy(opts, :pages, fn -> glue().pages(html) end)
      files = files!(html, blueprint: blueprint, pages: pages)
      files = Keyword.get(opts, :edit, & &1).(files)
      dir = tmp("probe-#{blueprint}")

      with_store(
        fn store_env ->
          write_tree(files, dir)
          with_test_deps(dir)
          {_out, 0, deps_env} = dependencies!(dir, opts)
          env = [{"MIX_ENV", "test"} | deps_env] ++ store_env
          backend? = Map.has_key?(files, "priv/repo/seeds.exs")

          with {_out, 0} <- if(backend?, do: codegen(dir, env), else: {"", 0}),
               {_out, 0} <- if(backend?, do: shell(dir, env, seed()), else: {"", 0}) do
            System.cmd(
              "mix",
              ["run", "--no-deps-check", "--no-start", "-e", "LagrangeApp.Probe.main()"],
              cd: dir,
              env: env
            )
          else
            {output, status} -> {output, status}
          end
        end,
        fn -> File.rm_rf!(dir) end
      )
    end

    @doc """
    Writes a set into a workspace, makes its dependencies and database ready,
    and calls `fun` with `%{root:, files:, mix:, gen:, rematerialize:}`, and
    `probe:` when given a set. Takes the set, or `html` and a blueprint.
    """
    def workspace!(files, fun) when is_map(files) do
      in_workspace(
        files,
        true,
        fn root, mix, _env ->
          %{
            gen: &mix.(gen(&1) <> " < /dev/null"),
            rematerialize: fn html, opts ->
              result = glue().materialize(root, html, [app: @app] ++ opts)
              glue().pin(root)
              result
            end,
            probe: fn -> probe(root, mix) end
          }
        end,
        fun
      )
    end

    def workspace!(html, blueprint, fun) when is_binary(html),
      do: workspace!(html, blueprint, [], fun)

    @doc """
    `workspace!/3` over `html` on `blueprint`, materialized with `opts[:pages]`
    when given. Its `probe:` takes an edit of the set, writes it, runs the
    app's probe as `probe!/3` does and restores the set: `{stdout, status}`.
    """
    def workspace!(html, blueprint, opts, fun) when is_binary(html) do
      files = files!(html, [blueprint: blueprint] ++ Keyword.take(opts, [:pages]))

      in_workspace(
        files,
        false,
        fn root, mix, env ->
          %{
            gen: &mix.(gen(&1)),
            rematerialize: fn -> glue().write_workspace(root, files) end,
            probe: fn edit -> probe_edited(root, files, edit, mix, env) end
          }
        end,
        fun
      )
    end

    @doc """
    `workspace!/4` held open in a process of its own until the calling
    module's tests end. Call from `setup_all`; returns the workspace map.
    """
    def hold_workspace!(html, blueprint, opts \\ []) do
      parent = self()
      ref = make_ref()
      callers = [parent | Process.get(:"$callers", [])]

      holder =
        spawn(fn ->
          Process.put(:"$callers", callers)
          hold(parent, ref, fn fun -> workspace!(html, blueprint, opts, fun) end)
        end)

      ExUnit.Callbacks.on_exit(fn ->
        monitor = Process.monitor(holder)
        send(holder, ref)

        receive do
          {:DOWN, ^monitor, :process, ^holder, _reason} -> :ok
        after
          50_000 -> :ok
        end
      end)

      receive do
        {^ref, {:ok, ws}} -> ws
        {^ref, {:error, error, stacktrace}} -> reraise error, stacktrace
      end
    end

    defp hold(parent, ref, open) do
      open.(fn ws ->
        send(parent, {ref, {:ok, ws}})

        receive do
          ^ref -> :ok
        end
      end)
    rescue
      error -> send(parent, {ref, {:error, error, __STACKTRACE__}})
    end

    defp probe_edited(root, files, edit, mix, env) do
      changed = for {path, source} <- edit.(files), files[path] != source, do: {path, source}
      Enum.each(changed, fn {path, source} -> File.write!(Path.join(root, path), source) end)

      try do
        seed_once(root, files, mix)

        System.cmd(
          "mix",
          ["run", "--no-deps-check", "--no-start", "-e", "LagrangeApp.Probe.main()"],
          cd: root,
          env: env
        )
      after
        Enum.each(changed, fn {path, _source} ->
          case files do
            %{^path => original} -> File.write!(Path.join(root, path), original)
            _added -> File.rm(Path.join(root, path))
          end
        end)
      end
    end

    defp seed_once(root, files, mix) do
      marker = Path.join([root, "_build", ".seeded"])

      if Map.has_key?(files, "priv/repo/seeds.exs") and not File.exists?(marker) do
        {_out, 0} = mix.(seed())
        File.touch!(marker)
      end
    end

    defp in_workspace(files, pin?, extra, fun) do
      root =
        glue().workspace("generated-app-#{System.pid()}-#{System.unique_integer([:positive])}")

      with_store(
        fn store_env ->
          {:ok, _commit} = glue().write_workspace(root, files)
          if pin?, do: glue().pin(root)
          with_test_deps(root)
          with_umbrella_versions(root)
          {_out, 0, deps_env} = dependencies!(root)
          env = [{"MIX_ENV", "test"} | deps_env] ++ store_env
          mix = &shell(root, env, &1)

          {_out, 0} = if backend?(root, files), do: codegen(root, env), else: {"", 0}

          fun.(Map.merge(%{root: root, files: files, mix: mix}, extra.(root, mix, env)))
        end,
        fn -> File.rm_rf!(root) end
      )
    end

    defp backend?(root, files) do
      File.exists?(Path.join([root, "lib", @app, "repo.ex"])) or
        (Map.has_key?(files, "priv/repo/seeds.exs") and
           (files["mix.exs"] || "") =~ "ash_postgres")
    end

    defp gen(args),
      do:
        "mix do deps.loadpaths --no-deps-check + deps.compile lagrange_gen + lagrange_gen.gen." <>
          args

    @doc "Runs `mix ash.codegen` in `dir` under one unit of the `:ash_codegen` share, when declared."
    def codegen(dir, env), do: shared(:ash_codegen, fn -> shell(dir, env, @codegen) end)

    defp shared(name, fun) do
      shares = LagrangeTestKit.Shares

      if Process.whereis(shares) && Map.has_key?(shares.capacities(), name) do
        task =
          Task.async(fn ->
            :ok = shares.claim([name])
            fun.()
          end)

        Task.await(task, :infinity)
      else
        fun.()
      end
    end

    defp probe(root, mix) do
      if File.exists?(Path.join([root, "lib", @app, "repo.ex"])) do
        {_out, 0} = mix.(@codegen)
        {_out, 0} = mix.(seed())
      end

      mix.(glue().probe_command())
    end

    @doc false
    def seed do
      repo = Macro.camelize(@app) <> ".Repo"

      ~s|mix run --no-deps-check -e 'Ecto.Migrator.run(#{repo}, :up, all: true, log: false); | <>
        ~s|Code.require_file("priv/repo/seeds.exs")'|
    end

    @doc "Rows of `entity` under the app's content domain, in the workspace's database."
    def count!(ws, entity) do
      resource = "#{Macro.camelize(@app)}.Content.#{entity}"
      repo = Macro.camelize(@app) <> ".Repo"

      {output, 0} =
        ws.mix.(
          ~s|mix run --no-deps-check -e 'Ecto.Migrator.run(#{repo}, :up, all: true, log: false); | <>
            ~s|IO.puts("count=" <> to_string(Ash.count!(#{resource}, authorize?: false)))'|
        )

      [_, count] = Regex.run(~r/count=(\d+)/, output)
      String.to_integer(count)
    end

    @doc "Every file under `root` but the repository's, `_build` and `deps`, as `path => contents`."
    def tree(root) do
      root
      |> Path.join("**")
      |> Path.wildcard(match_dot: true)
      |> Enum.reject(&(File.dir?(&1) or String.match?(&1, ~r{/(\.git|_build|deps)/})))
      |> Map.new(&{Path.relative_to(&1, root), File.read!(&1)})
    end

    @doc "The JSON objects a probe printed, one per line."
    def findings(stdout) do
      stdout
      |> String.split("\n", trim: true)
      |> Enum.flat_map(fn line ->
        case Jason.decode(line) do
          {:ok, %{} = object} -> [object]
          _not_json -> []
        end
      end)
    end

    @doc "Where a generated app's `Esbuild` keeps its binary across runs."
    def esbuild_path, do: Path.join([System.tmp_dir!(), "lagrange-contract-esbuild", "esbuild"])

    @doc "Asserts the suite passed and ran a test, with the output's tail on failure."
    def assert_passed!({output, status, _results}) do
      assert status == 0, "the application's `mix test` exited #{status}\n\n" <> tail(output)

      assert output =~
               ~r/([1-9]\d* tests?, 0 failures|Result: ([1-9]\d*)\/\2 passed|Result: [1-9]\d* passed)/,
             "no test ran\n\n" <> tail(output)

      output
    end

    @doc "The last 80 lines of `output`."
    def tail(output), do: tail(output, 80)

    @doc "The last `lines` lines of `output`."
    def tail(output, lines) do
      output
      |> String.replace_invalid()
      |> String.split("\n")
      |> Enum.take(-lines)
      |> Enum.join("\n")
    end

    @doc "The outcome of each test file the suite ran, `:passed` or `:failed`."
    def outcome({_output, _status, results}, file), do: Map.get(results, file)

    @doc false
    def with_store(fun, cleanup) do
      id = Ash.UUID.generate()

      try do
        fun.(glue().open_store(id))
      after
        glue().close_store(id)
        cleanup.()
      end
    end

    @doc false
    def tmp(prefix),
      do:
        Path.join(
          System.tmp_dir!(),
          "#{prefix}-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

    @doc false
    def shell(dir, env, command) do
      {output, status} =
        System.cmd("sh", ["-c", command], cd: dir, stderr_to_stdout: true, env: env)

      {"$ " <> command <> "\n" <> String.replace_invalid(output), status}
    end

    @formatter """
    defmodule Lagrange.TestKit.GeneratedApp.Results do
      use GenServer
      def init(_opts), do: {:ok, %{}}

      def handle_cast({:test_finished, %ExUnit.Test{} = test}, acc) do
        file = Path.relative_to_cwd(test.tags.file)
        failed? = match?({:failed, _}, test.state) or match?({:invalid, _}, test.state)
        {:noreply, Map.update(acc, file, outcome(failed?), &if(failed?, do: :failed, else: &1))}
      end

      def handle_cast({:suite_finished, _times}, acc) do
        File.write!("contract_results.etf", :erlang.term_to_binary(acc))
        {:noreply, acc}
      end

      def handle_cast(_event, acc), do: {:noreply, acc}

      defp outcome(true), do: :failed
      defp outcome(false), do: :passed
    end
    """

    @doc false
    def recording(files) do
      Map.update!(files, "test/test_helper.exs", fn helper ->
        @formatter <>
          helper <>
          "\nExUnit.configure(formatters: [ExUnit.CLIFormatter, Lagrange.TestKit.GeneratedApp.Results])\n"
      end)
    end

    @doc false
    def results(dir) do
      case File.read(Path.join(dir, "contract_results.etf")) do
        {:ok, binary} -> :erlang.binary_to_term(binary)
        {:error, _none} -> %{}
      end
    end

    defp test_helper do
      """
      Ecto.Migrator.run(#{Macro.camelize(@app)}.Repo, :up, all: true, log: false)
      ExUnit.start()
      """
    end

    @doc false
    def write_tree(files, dir) do
      for {path, contents} <- files do
        full = Path.join(dir, path)
        File.mkdir_p!(Path.dirname(full))
        File.write!(full, contents)
      end

      :ok
    end

    @doc false
    def with_test_deps(dir) do
      mix_exs = Path.join(dir, "mix.exs")
      source = File.read!(mix_exs)
      # ⚠️ lagrange_resource built in test starts these, so the app locks them to load them.
      runtime =
        if source =~ "{:lagrange_resource,", do: ~w(ash_state_machine picosat_elixir), else: []

      missing = Enum.reject(@test_deps ++ runtime, &(source =~ "{:#{&1},"))

      if missing != [] do
        umbrella = umbrella_lock()
        lock_path = Path.join(dir, "mix.lock")
        lock = Mix.Dep.Lock.read(lock_path)

        deps =
          Enum.map_join(missing, "", fn name ->
            {:hex, _, version, _, _, _, _, _} = umbrella[String.to_atom(name)]
            ~s(,\n      {:#{name}, "== #{version}", only: :test})
          end)

        File.write!(
          mix_exs,
          String.replace(source, ~r/(\{:jason, "[^"]+"\})/, "\\1" <> deps, global: false)
        )

        write_lock!(Map.merge(closure(missing, umbrella), lock), lock_path)
      end

      :ok
    end

    @doc false
    def with_umbrella_versions(dir) do
      lock_path = Path.join(dir, "mix.lock")
      lock = Mix.Dep.Lock.read(lock_path)
      write_lock!(Map.merge(lock, Map.take(umbrella_lock(), Map.keys(lock))), lock_path)
    end

    @doc false
    def with_locked_deps(dir) do
      umbrella = umbrella_lock()
      lock_path = Path.join(dir, "mix.lock")
      lock = Mix.Dep.Lock.read(lock_path)

      named =
        ~r/\{:(\w+),/
        |> Regex.scan(read(Path.join(dir, "mix.exs")), capture: :all_but_first)
        |> List.flatten()
        |> Enum.map(&String.to_atom/1)
        |> Enum.filter(&Map.has_key?(umbrella, &1))

      pinned = Map.merge(lock, Map.take(umbrella, Map.keys(lock)))
      locked = Map.merge(closure(Enum.reject(named, &Map.has_key?(lock, &1)), umbrella), pinned)
      if locked != lock, do: write_lock!(locked, lock_path)
      :ok
    end

    defp read(path) do
      case File.read(path) do
        {:ok, source} -> source
        {:error, _none} -> ""
      end
    end

    @doc """
    Gives the tree at `dir` its dependencies and returns `{output, status,
    env}`: with `deps: :run_cache` (the default) a copy of the run's cache
    and this checkout's build, resolved offline; with `deps: :fetch` the
    registry's, fetched and compiled.
    """
    def dependencies!(dir, opts \\ []) do
      mode = Keyword.get(opts, :deps, :run_cache)
      :telemetry.execute(@build, %{system_time: System.system_time()}, %{root: dir, deps: mode})
      fetched(dir, mode, Keyword.get(opts, :env, []))
    end

    defp fetched(dir, :run_cache, extra) do
      env = DepsCache.clone_into!(cached!(dir), dir)
      {output, status} = shell(dir, [{"MIX_ENV", "test"} | env] ++ extra, "mix deps.get")
      clone_dependencies(dir)
      {output, status, env}
    end

    defp fetched(dir, :fetch, extra) do
      env = [{"MIX_DEPS_PATH", Path.join(dir, "deps")}]
      test_env = [{"MIX_ENV", "test"} | env] ++ extra

      with {fetched, 0} <- shell(dir, test_env, "mix deps.get"),
           {compiled, 0} <- shell(dir, test_env, "mix deps.compile") do
        {fetched <> compiled, 0, env}
      else
        {output, status} -> {output, status, env}
      end
    end

    @doc false
    def clone_dependencies(dir) do
      copy_built!([:lagrange_gen | locked(dir)], Path.join([dir, "_build", "test", "lib"]))
    end

    @doc false
    def own_deps(dir) do
      target = Path.join(dir, "deps")
      File.mkdir_p!(target)

      for name <- locked(dir),
          name = Atom.to_string(name),
          from = Path.join(Mix.Project.deps_path(), name),
          to = Path.join(target, name),
          File.dir?(from) and not File.exists?(to),
          do: clone!(from, to)

      target
    end

    defp locked(dir), do: Map.keys(Mix.Dep.Lock.read(Path.join(dir, "mix.lock")))

    @doc false
    def umbrella_lock, do: Mix.Dep.Lock.read(Path.join(umbrella_root(), "mix.lock"))

    defp umbrella_root do
      cwd = File.cwd!()
      if File.exists?(Path.join(cwd, "apps")), do: cwd, else: Path.expand("../..", cwd)
    end

    defp closure(names, umbrella), do: closure(names, umbrella, %{})

    defp closure([], _umbrella, acc), do: acc

    defp closure([name | rest], umbrella, acc) do
      key = if is_atom(name), do: name, else: String.to_atom(name)

      if Map.has_key?(acc, key) do
        closure(rest, umbrella, acc)
      else
        entry = Map.fetch!(umbrella, key)
        closure(children(entry) ++ rest, umbrella, Map.put(acc, key, entry))
      end
    end

    defp children({:hex, _, _, _, _, deps, _, _}),
      do: for({child, _req, opts} <- deps, not opts[:optional], do: child)

    defp children(_entry), do: []

    @manifest Path.join(".mix", "compile.erlang")

    @doc false
    @spec copy_built!([atom() | String.t()], String.t()) :: :ok
    def copy_built!(names, target) do
      source = Path.join(Mix.Project.build_path(), "lib")
      File.mkdir_p!(target)

      for name <-
            Enum.uniq(
              names ++
                [
                  :lagrange_app,
                  :lagrange_gen,
                  :lagrange_resource,
                  :lagrange_test_kit,
                  :gatehouse,
                  :gatehouse_seat,
                  :lagrange_boundary
                ]
            ),
          name = to_string(name),
          from = Path.join(source, name),
          to = Path.join(target, name),
          File.dir?(from) and not File.exists?(to) do
        clone!(from, to)
        File.rm(Path.join(to, @manifest))
      end

      :ok
    end

    @doc false
    @spec write_lock!(map(), String.t()) :: :ok
    def write_lock!(lock, path) do
      entries =
        for {app, entry} <- Enum.sort(lock) do
          [~s(  "#{app}": ), inspect(entry, limit: :infinity, printable_limit: :infinity), ",\n"]
        end

      File.write!(path, ["%{\n", entries, "}\n"])
    end

    @doc false
    @spec clone!(String.t(), String.t()) :: :ok
    def clone!(from, to) do
      flags =
        if match?({:unix, :darwin}, :os.type()), do: ["-cRL"], else: ["-RL", "--reflink=auto"]

      {_out, 0} = System.cmd("cp", flags ++ [from, to])
      :ok
    end
  end
end
