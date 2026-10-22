defmodule Axonn.Umbrella.MixProject do
  use Mix.Project

  def project do
    [
      apps_path: "apps",
      version: "0.1.0",
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() != :dev,
      deps: deps(),
      releases: releases(),
      aliases: aliases(),
      usage_rules: usage_rules(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  def cli do
    [
      preferred_envs: [
        precommit: :test,
        prepush: :test,
        "gates.check": :test,
        "docs.rules": :test,
        "docs.refs": :test,
        fix: :test,
        "test.lanes": :test,
        "test.affected": :test,
        "test.contracts": :test,
        "test.tiers": :test,
        "test.quarantine": :test,
        "test.durations": :test,
        "test.generated_deps": :test,
        "test.live": :test,
        "test.properties": :test,
        verify: :test,
        "openspec.check": :test,
        "axonn.test.db": :test,
        "lint.examples": :test,
        "lint.tautology": :test,
        "lint.max_runs": :test,
        "lint.untested_actions": :test
      ]
    ]
  end

  defp deps do
    [
      {:ecto, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash, "~> 3.0"},
      {:usage_rules, "~> 1.0", only: [:dev]},
      # Required to run "mix format" on ~H/.heex files from the umbrella root
      {:phoenix_live_view, ">= 0.0.0"},
      # `Spark.Formatter` needs it at the root. ⚠️ No `only:`: `rewrite` depends on it
      # unrestricted, and an `only:` narrower than a dependency's is a hard `mix` error.
      {:sourceror, ">= 0.0.0"},

      # Lets Foundry Studio run `mix foundry.project.context` here; never in a release.
      {:foundry, "~> 0.4.0", hex: :foundry_stack, only: [:dev], runtime: false}
    ]
  end

  # An umbrella needs an explicit release; `axonn_web` pulls in `axonn` and `ash_sandbox`.
  # `axonn_admin` rides in the same release and starts its endpoint only when
  # `AXONN_ADMIN_HOST` is set.
  defp releases do
    [
      axonn: [
        applications: [axonn: :permanent, axonn_web: :permanent, axonn_admin: :permanent],
        include_executables_for: [:unix],
        steps: [:assemble, &strip_dev_seeds/1, &write_sandbox_boot/1, &write_commit/1]
      ]
    ]
  end

  # `deployment/FR-005/S2`: no release carries the dev seeds and their known password.
  defp strip_dev_seeds(release) do
    for seeds <- Path.wildcard(Path.join(release.path, "lib/*/priv/repo/seeds.exs")) do
      File.rm!(seeds)
    end

    release
  end

  # ⚠️ A sandbox boots from `$ROOT/bin/start.boot`, which a release lacks and no test sees;
  # this writes a kernel-and-stdlib boot there (`start_clean` would load the platform).
  defp write_sandbox_boot(release) do
    base = Path.join([release.path, "bin", "start"])

    :ok = Mix.Release.make_boot_script(release, base, kernel: :permanent, stdlib: :permanent)

    {:ok, [{:script, id, instructions}]} = :file.consult(~c"#{base}.script")

    instructions =
      Enum.map(instructions, fn
        {:path, paths} -> {:path, Enum.map(paths, &root_relative/1)}
        other -> other
      end)

    File.write!(base <> ".boot", :erlang.term_to_binary({:script, id, instructions}))
    File.rm!(base <> ".script")
    File.rm!(base <> ".rel")
    release
  end

  # `deployment/FR-020/S1`: the release names the commit it was built from.
  defp write_commit(release) do
    commit =
      with git when is_binary(git) <- System.find_executable("git"),
           {sha, 0} <- System.cmd(git, ["rev-parse", "HEAD"], stderr_to_stdout: true) do
        String.trim(sha)
      else
        _ -> System.get_env("AXONN_RELEASE_COMMIT", "unknown")
      end

    File.write!(Path.join(release.path, "COMMIT"), commit <> "\n")
    release
  end

  defp root_relative(path) do
    path |> to_string() |> String.replace_prefix("$RELEASE_LIB/", "$ROOT/lib/") |> to_charlist()
  end

  defp in_axonn(task, args) do
    case System.cmd("mix", [task | args], cd: "apps/axonn", into: IO.stream()) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("mix #{task} in apps/axonn exited with #{status}")
    end
  end

  defp aliases do
    [
      # Installs the git hooks, fetches the root's own deps (`usage_rules`, `foundry`),
      # which no app's `deps.get` reaches, then runs `mix setup` in each app.
      setup: [&install_git_hooks/1, &install_merge_driver/1, "deps.get", "cmd mix setup"],
      # The product on every commit, and on trunk push the product, process and
      # suites: the steps and their fixes are `Ops.Gates`, the table docs/agents/gates.md.
      precommit: [&gates(&1, "precommit")],
      prepush: [&gates(&1, "prepush")],
      # Each layer's domains against its own snapshots and migrations (`platform/FR-047`).
      "ash.codegen": [&in_axonn("ash.codegen", &1)],
      "ecto.migrate": [&in_axonn("ecto.migrate", &1)],
      "ecto.rollback": [&in_axonn("ecto.rollback", &1)],
      "ecto.migrations": [&in_axonn("ecto.migrations", &1)],
      "ecto.setup": [&in_axonn("ecto.setup", &1)],
      "ecto.reset": [&in_axonn("ecto.reset", &1)],
      # The gate table in docs/agents/gates.md against `Ops.Gates`; `--write` regenerates it.
      "gates.check": [&gates_check/1],
      # Each rule in CLAUDE.md and docs/agents cites its check or counts as unenforced.
      "docs.rules": [&docs_rules/1],
      # Each package's surface against its baseline (`platform/FR-040`); `--write` rewrites it.
      package_surface: [&package_surface/1],
      # Where each app test holding a framework or capability-only key belongs (`testing/FR-022`).
      "tests.outcomes": [&tests_outcomes/1],
      # Runs precommit, then the mechanical fix of each failed step; never raises a ceiling.
      fix: [&gates_fix/1],
      # Every suite in lanes at once, the first three in partitions: apps/axonn less
      # :machine_global, :machine_global, apps/axonn_web with the browser tier required and
      # :a11y and :soak on, then every other app and package with a test suite.
      # `--full` records passes and fails on a closure miss (`testing/FR-004`).
      "test.lanes": ["compile", &test_lanes/1],
      # The tests whose closure changed, in the same lanes (`testing/FR-002`).
      "test.affected": [&test_affected/1],
      # Open changes' contract graders, all or the named change ids.
      "test.contracts": [&test_contracts/1],
      "test.tiers": [&test_tiers/1],
      # The quarantined tests, report-only: never fails (`testing/FR-050`).
      "test.quarantine": [&test_quarantine/1],
      # The slowest recorded files, or with `--tests` the slowest tests (`testing/FR-050`).
      "test.durations": [&test_durations/1],
      # Fills the test-generated apps' dependency cache from the registry (`testing/FR-042`).
      "test.generated_deps": [&generated_deps/1],
      # Real model calls; on request only, never a gate step.
      "test.live": [&test_live/1],
      # Every property at the nightly profile (`verification/FR-019`).
      "test.properties": [&test_properties/1],
      # On demand only, never a gate step (`verification/FR-020`).
      mutate: [&mutate/1],
      # T0, the agent loop's gate 30.
      verify: [
        "format --check-formatted",
        "deps.unlock --check-unused",
        "openspec.ash.sync --check",
        # Every OpenSpec and docs process check, mutants.check included.
        "openspec.check"
      ]
    ]
  end

  # `core.hooksPath` is per clone, so a fresh clone or worktree gets the hooks from `setup`.
  defp install_git_hooks(_args) do
    case System.cmd("git", ["config", "core.hooksPath", ".githooks"], stderr_to_stdout: true) do
      {_, 0} ->
        Mix.shell().info(
          "git core.hooksPath -> .githooks (commit-msg checks the message, pre-push runs `mix prepush` for main or `mix openspec.check`)"
        )

      {output, status} ->
        # Not a raise: a source tarball is no git checkout, and `mix setup` still works there.
        Mix.shell().info([
          :yellow,
          "could not set core.hooksPath (git exited #{status}); pre-push gate not installed\n",
          output
        ])
    end
  end

  # verification/FR-051: `.gitattributes` names the driver; this clone's config defines it.
  defp install_merge_driver(_args) do
    driver = "elixir ops/scripts/bookkeeping_merge.exs %O %A %B %P %L"

    results =
      for {key, value} <- [name: "ceilings and baselines by row key", driver: driver] do
        System.cmd("git", ["config", "merge.bookkeeping.#{key}", value], stderr_to_stdout: true)
      end

    case Enum.find(results, fn {_, status} -> status != 0 end) do
      nil ->
        Mix.shell().info("git merge.bookkeeping -> #{driver}")

      {output, status} ->
        Mix.shell().info([
          :yellow,
          "could not register the bookkeeping merge driver (git exited #{status}); " <>
            "ceilings and baselines merge as text\n",
          output
        ])
    end
  end

  defp test_lanes(args) do
    if "--full" in args do
      selection = test_closure().full(File.cwd!())
      test_side_by_side(recorded(side_by_side_lanes(args -- ["--full"]), selection), selection)
    else
      test_side_by_side(side_by_side_lanes(args), nil)
    end
  end

  # `--gate` adds every open change's graders and the due gate tiers to the same pool,
  # unless `--part product` narrows the run to the product files.
  defp test_affected(args) do
    product? = ["--part", "product"] in Enum.chunk_every(args, 2, 1)
    gate = if "--gate" in args and not product?, do: contract_lanes([]) ++ due_tiers(), else: []

    case {test_closure().select(File.cwd!(), args -- ["--gate"]), gate} do
      {:none, []} ->
        :ok

      {:none, gate} ->
        Mix.Task.run("compile")
        test_side_by_side(gate, nil)

      {{:run, selection}, gate} ->
        Mix.Task.run("compile")
        test_side_by_side(recorded(affected_lanes(selection), selection) ++ gate, selection)
    end
  end

  defp recorded(lanes, selection) do
    for {name, dir, args, env} <- lanes,
        do: {name, dir, args, [{"AXONN_TEST_PASSES", selection.run} | env]}
  end

  defp test_contracts(changes) do
    case contract_lanes(changes) do
      [] ->
        Mix.shell().info("contracts: no open change has a grader")

      lanes ->
        Mix.Task.run("compile")
        test_side_by_side(lanes, nil)
    end
  end

  # A lane per app the graders' `contract.yaml` scenarios name, `axonn` for a grader
  # no scenario names. `changes` narrows the run to those change ids; with none, a
  # draft's graders and a contract's fixtures stay out. A grader tagged `pending:`
  # waits on an open task its reason names and stays out too.
  defp contract_lanes(changes) do
    env = lane_env()
    apps = contract_apps()

    "openspec/changes/*/contract/**/*_test.exs"
    |> Path.wildcard()
    |> Enum.reject(&String.contains?(&1, "/contract/fixtures/"))
    |> Enum.filter(fn path ->
      change = Enum.at(Path.split(path), 2)
      if changes == [], do: not draft?(change), else: change in changes
    end)
    |> Enum.group_by(&Map.get(apps, &1, "axonn"))
    |> Enum.sort()
    |> Enum.map(fn {app, files} ->
      dir = "apps/" <> app
      app_env = if app == "axonn_web", do: web_env(env), else: env

      {"contracts-" <> app, dir, ["--exclude", "pending" | Enum.map(files, &("../../" <> &1))],
       app_env}
    end)
  end

  defp draft?(change) do
    case File.read(Path.join(["openspec/changes", change, ".openspec.yaml"])) do
      {:ok, yaml} -> yaml =~ ~r/^status:\s*draft\s*$/m
      _ -> false
    end
  end

  defp contract_apps do
    for yaml <- Path.wildcard("openspec/changes/*/contract.yaml"),
        scenario <- yaml |> File.read!() |> String.split(~r/^\s*- /m),
        [_, test] <- [Regex.run(~r/^\s*test:\s*(\S+)/m, scenario)],
        [_, app] <- [Regex.run(~r/^\s*app:\s*(\w+)/m, scenario)],
        into: %{},
        do: {Path.join(Path.dirname(yaml), test), app}
  end

  defp test_tiers(_args) do
    Mix.Task.run("compile")
    test_side_by_side(due_tiers(), nil)
  end

  defp due_tiers do
    unless linux_host?() do
      Mix.shell().info(
        "linux_bind_mount: not run, this host is not Linux and its Docker VM remaps uids across a bind mount"
      )
    end

    affected = test_closure()
    store = Ops.TestClosure.Store.default(".")
    graph = affected.graph(".", store)
    Enum.flat_map(tier_lanes(), &due_tier(&1, graph, store, affected))
  end

  defp test_quarantine(_args) do
    Mix.Task.run("compile")
    Code.require_file("ops/lib/quarantine.ex")
    root = File.cwd!()

    Ops.Quarantine.report(Enum.map(Ops.Quarantine.suites(root), &Path.join(root, &1)),
      args: fn dir -> compiled(Path.relative_to(dir, root)) end,
      env: fn dir -> suite_env(Path.relative_to(dir, root)) end
    )
  end

  defp test_durations(args) do
    Code.require_file("ops/lib/test_closure.ex")
    store = Ops.TestClosure.Store.default(".")

    {label, times} =
      if "--tests" in args,
        do: {"test", Ops.TestClosure.Store.test_durations(store)},
        else: {"file", Ops.TestClosure.Store.durations(store, :plain)}

    times
    |> Enum.sort_by(&elem(&1, 1), :desc)
    |> Enum.take(25)
    |> Enum.each(fn {name, ms} -> Mix.shell().info("#{ms} ms  #{label}  #{name}") end)
  end

  defp test_live(_args) do
    Mix.Task.run("compile")
    test_side_by_side(live_lanes(), nil)
  end

  # A tier lane runs only its tagged files with no pass recorded in the tier's own store,
  # since a pass under `--only` says nothing about the file's other tests.
  defp due_tier({name, dir, ["--only", tag], env}, graph, passes, affected) do
    store = Path.join([Path.dirname(passes), "axonn-test-tiers", tag])

    files =
      for test <- graph.tests,
          Ops.TestClosure.app_dir(test) == dir,
          tier_registry().tagged?(File.read!(test), tag),
          do: test

    case Ops.TestClosure.unpassed_in(graph, store, files) do
      [] ->
        Mix.shell().info("#{name}: #{length(files)} tagged files, every one recorded passing")
        []

      due ->
        selection = affected.selection(graph, store, due)
        args = ["--only", tag | Enum.map(due, &Path.relative_to(&1, dir))]
        [{name, dir, args, [{"AXONN_TEST_PASSES", selection.run} | env]}]
    end
  end

  defp due_tier(lane, _graph, _store, _affected), do: [lane]

  defp test_properties(_args) do
    Mix.Task.run("compile")
    test_side_by_side(property_lanes(), nil)
  end

  # The property tests of each app with properties, at `AXONN_PROPERTY_RUNS`'s nightly count.
  defp property_lanes do
    env = [{"AXONN_PROPERTY_RUNS", System.get_env("AXONN_PROPERTY_RUNS", "1000")} | lane_env()]

    [
      {"properties-axonn", "apps/axonn", ["--only", "property"], env},
      {"properties-axonn_web", "apps/axonn_web", ["--only", "property"], web_env(env)}
    ]
  end

  # The lanes of the tier registry (`testing/FR-031`): gate lanes for `mix test.tiers`,
  # live ones for `mix test.live` only.
  defp tier_lanes, do: Enum.map(tier_registry().gate(&suite_env/1), &elem(&1, 1))

  defp live_lanes, do: Enum.map(tier_registry().live(&suite_env/1), &elem(&1, 1))

  defp tier_registry do
    Code.require_file("ops/lib/tier_lanes.ex")
    Ops.TierLanes
  end

  defp suite_env("apps/axonn_web"), do: web_env(lane_env())
  defp suite_env("packages/" <> _), do: [{"MIX_DEPS_PATH", Path.expand("deps")} | lane_env()]
  defp suite_env(_suite), do: lane_env()

  defp linux_host?, do: :os.type() == {:unix, :linux}

  defp test_closure do
    Code.require_file("ops/lib/test_closure/affected.ex")
    Ops.TestClosure.Affected
  end

  defp mutate(args) do
    Code.require_file("ops/lib/mutation.ex")
    Ops.Mutation.CLI.main(args)
  end

  # Lanes side by side, each its own `mix test` and so its own Postgres container, a log
  # per lane; a green lane prints its result line, a red one its log from the first
  # failure. A `selection` reports its closure misses.
  defp test_side_by_side(lanes, selection) do
    compile_shared_build()

    dir =
      Path.join(
        System.tmp_dir!(),
        "axonn-prepush-#{System.system_time(:second)}-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(dir)
    lanes = with_generated_deps(lanes, dir)

    started = System.monotonic_time(:second)
    Mix.shell().info("Running #{Enum.map_join(lanes, ", ", &elem(&1, 0))} side by side")

    slots = lane_slots()

    runs =
      for {{name, app_dir, lane_args, env}, index} <- Enum.with_index(lanes) do
        log = Path.join(dir, "#{name}.log")
        # Libraries name scratch files with per-VM counters, which collide across lanes.
        tmp = Path.join(dir, "t#{index}")
        File.mkdir_p!(tmp)

        command =
          case lane_args do
            {:script, script} -> [script]
            args -> ["mix", "test" | args ++ compiled(app_dir)]
          end

        Mix.shell().info("  #{name}: #{Enum.join(command, " ")} in #{app_dir}, #{log}")

        lane_key = is_list(lane_args) && test_closure().lane_key(app_dir, lane_args)

        task =
          Task.async(fn ->
            send(slots, {:take, self()})

            receive do
              :slot -> :ok
            end

            began = System.monotonic_time(:millisecond)

            # The shell writes the log itself: a process a test left behind then holds a
            # file, not a pipe this task would wait on after `mix test` has exited.
            {_out, status} =
              System.cmd(
                "/bin/sh",
                ["-c", ~S(exec "$@" >"$0" 2>&1), log | command],
                cd: app_dir,
                env: [{"TMPDIR", tmp <> "/"} | env]
              )

            send(slots, {:give, self()})

            if status == 0 and lane_key do
              Ops.TestClosure.Store.record_duration(
                Ops.TestClosure.Store.default("."),
                lane_key,
                :lane,
                System.monotonic_time(:millisecond) - began
              )
            end

            status
          end)

        {name, log, task}
      end

    statuses =
      runs
      |> Enum.map(fn {name, _log, task} -> {name, task} end)
      |> await_side_by_side(started, [])
      |> Map.new()

    statuses =
      Map.new(statuses, fn {name, status} ->
        {name, retry_failures(Enum.find(lanes, &(elem(&1, 0) == name)), dir, status)}
      end)

    Enum.each(runs, fn {name, log, _task} -> report_side_by_side(name, log, statuses[name]) end)

    failed = for {name, _log, _task} <- runs, statuses[name] != 0, do: name
    misses = if selection, do: test_closure().misses(selection), else: []

    Enum.each(
      misses,
      &Mix.shell().error("  closure miss: #{&1} failed under a key that had passed")
    )

    cond do
      failed != [] -> Mix.raise("the suite failed in: #{Enum.join(failed, ", ")}")
      misses != [] -> Mix.raise("#{length(misses)} closure miss(es); see testing/FR-004")
      true -> :ok
    end
  end

  # A red lane's failed tests run once more, alone, after every lane has finished: side
  # by side, a browser or Docker test's deadline is mostly its neighbours' load. A test
  # that passes then is reported flaky and does not fail the run.
  defp retry_failures({name, app_dir, args, env}, dir, status)
       when status != 0 and is_list(args) do
    text = File.read!(Path.join(dir, "#{name}.log"))

    failed =
      for [_, location] <-
            Regex.scan(~r/^\s+\d+\) (?:test|property) .*\n\s+(\S+_test\.exs:\d+)$/m, text),
          uniq: true,
          do: location

    failed =
      failed ++
        for [_, module] <- Regex.scan(~r/^\s+\d+\) ([\w.]+): failure on setup_all/m, text),
            {files, 0} =
              System.cmd("git", ["grep", "-l", "defmodule #{module} do", "--", "test"],
                cd: app_dir
              ),
            file <- String.split(files, "\n", trim: true),
            uniq: true,
            do: file

    if failed != [] and length(failed) <= 10 do
      retry = Path.join(dir, "#{name}-retry.log")
      Mix.shell().info("  #{name}: retrying #{length(failed)} failed test(s) alone, #{retry}")

      {_out, retry_status} =
        System.cmd(
          "/bin/sh",
          ["-c", ~S(exec "$@" >"$0" 2>&1), retry, "mix", "test" | tag_filters(args) ++ failed],
          cd: app_dir,
          env: env
        )

      if retry_status == 0 do
        Mix.shell().error("  #{name}: flaky, passed on retry: #{Enum.join(failed, ", ")}")
        0
      else
        status
      end
    else
      status
    end
  end

  defp retry_failures(_lane, _dir, status), do: status

  defp tag_filters(args) do
    args
    |> Enum.chunk_every(2, 1, [nil])
    |> Enum.flat_map(fn
      [flag, value] when flag in ["--only", "--exclude", "--include"] -> [flag, value]
      _other -> []
    end)
  end

  # Lanes past `lanes_at_once/0` wait their turn, first asked first started; the
  # :machine_global lanes, the longest, are asked first. One slot server serves every
  # side-by-side run in this VM, so prepush's concurrent steps share the limit.
  defp lane_slots do
    case Process.whereis(:axonn_lane_slots) do
      nil ->
        pid = spawn(fn -> lane_slots(lanes_at_once(), :queue.new(), %{}) end)

        try do
          Process.register(pid, :axonn_lane_slots)
          pid
        rescue
          ArgumentError ->
            Process.exit(pid, :kill)
            Process.whereis(:axonn_lane_slots)
        end

      pid ->
        pid
    end
  end

  defp lane_slots(free, waiting, held) do
    receive do
      {:take, lane} when free > 0 ->
        send(lane, :slot)
        lane_slots(free - 1, waiting, Map.put(held, lane, Process.monitor(lane)))

      {:take, lane} ->
        lane_slots(free, :queue.in(lane, waiting), held)

      {:give, lane} when is_map_key(held, lane) ->
        Process.demonitor(held[lane], [:flush])
        hand_on(free, waiting, Map.delete(held, lane))

      {:DOWN, _ref, :process, lane, _reason} when is_map_key(held, lane) ->
        hand_on(free, waiting, Map.delete(held, lane))
    end
  end

  defp hand_on(free, waiting, held) do
    case :queue.out(waiting) do
      {{:value, lane}, waiting} ->
        send(lane, :slot)
        lane_slots(free, waiting, Map.put(held, lane, Process.monitor(lane)))

      {:empty, waiting} ->
        lane_slots(free + 1, waiting, held)
    end
  end

  # Every lane at once runs the host past what it can carry, and the suite's time
  # budgets fail on that alone. `AXONN_TEST_LANES` sets the count.
  defp lanes_at_once do
    case Integer.parse(System.get_env("AXONN_TEST_LANES", "")) do
      {count, ""} when count > 0 -> count
      _unset -> max(div(System.schedulers_online(), 2), 2)
    end
  end

  # The umbrella is compiled before the lanes start and they share its `_build`: a lane
  # that compiled there, a stale dependency included, would pull modules from under the
  # lanes already running.
  defp compiled("apps/" <> _app), do: ["--no-compile", "--no-deps-check"]
  defp compiled(_own_build), do: []

  # In a child: `Mix.Task.run("compile")` is a no-op in a VM that already compiled,
  # so a dependency a step before made stale would reach the lanes.
  # `testing/FR-042`: one dependency cache per run, filled before any lane builds an app.
  defp with_generated_deps(lanes, dir) do
    if Enum.any?(lanes, &String.starts_with?(elem(&1, 0), "axonn-machine-global")) do
      Code.require_file("ops/lib/generated_deps.ex", __DIR__)

      case Ops.GeneratedDeps.fill(Path.join(dir, "generated-deps"), __DIR__) do
        {:ok, extra} ->
          Enum.map(lanes, fn {n, d, a, env} -> {n, d, a, extra ++ env} end)

        {:error, output} ->
          Mix.raise("filling the generated apps' dependency cache failed\n" <> output)
      end
    else
      lanes
    end
  end

  defp generated_deps(_args) do
    Code.require_file("ops/lib/generated_deps.ex", __DIR__)

    dir =
      System.get_env(Ops.GeneratedDeps.var()) ||
        Path.join(System.tmp_dir!(), "axonn-generated-deps")

    case Ops.GeneratedDeps.fill(dir, __DIR__) do
      {:ok, _env} ->
        Mix.shell().info("generated apps' dependency cache filled at #{dir}")

      {:error, output} ->
        Mix.raise("filling the generated apps' dependency cache failed\n" <> output)
    end
  end

  defp compile_shared_build do
    case System.cmd("mix", ["compile"], env: [{"MIX_ENV", "test"}], stderr_to_stdout: true) do
      {_out, 0} -> :ok
      {out, _status} -> Mix.raise("compile before the lanes failed\n" <> out)
    end
  end

  # `{name, app_dir, args, env}`, one per app or package with a `test/test_helper.exs`.
  # A full run never reuses the per-worktree database. The two `apps/axonn` lanes and
  # the `apps/axonn_web` lane each split into `AXONN_TEST_PARTITIONS` partitions
  # (`partitioned/2`). `AXONN_MACHINE_GLOBAL` keeps :machine_global in a partition of
  # its own lane. The web lanes carry the whole browser tier, a missing driver a
  # failure, and :a11y and :soak on. The admin lane needs no browser; the customer
  # endpoints it starts hash their ports apart (`config/test.exs`). A package builds in
  # its own `_build` on the umbrella's deps. Args given to `prepush` replace every
  # lane's args, and a lane left identical to an earlier one is dropped.
  defp base_lanes do
    env = lane_env()

    Enum.flat_map(test_dirs(), fn
      "apps/axonn" = dir ->
        [
          {"axonn", dir, ["--exclude", "machine_global:true"], env},
          {"axonn-machine-global", dir, ["--only", "machine_global:true"],
           [{"AXONN_MACHINE_GLOBAL", "1"} | env]}
        ]

      "apps/axonn_web" = dir ->
        [{"axonn_web", dir, [], web_env(env)}]

      "apps/" <> name = dir ->
        [{name, dir, [], env}]

      "packages/" <> name = dir ->
        [{name, dir, [], [{"MIX_DEPS_PATH", Path.expand("deps")} | env]}]

      "sdk/" <> name = dir ->
        [{name, dir, [], [{"MIX_DEPS_PATH", Path.expand("deps")} | env]}]
    end)
  end

  defp lane_env, do: [{"MIX_ENV", "test"}, {"AXONN_TEST_FRESH_DB", "1"}]

  defp web_env(env),
    do: env ++ [{"AXONN_REQUIRE_BROWSER", "1"}, {"AXONN_A11Y", "1"}, {"AXONN_SOAK", "1"}]

  defp test_dirs do
    "{apps,packages,sdk}/*/test/test_helper.exs"
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.dirname() |> Path.dirname()))
    |> Enum.sort()
  end

  # The selected files of each lane's app, split across as many lanes as its partitions
  # by recorded duration, each lane its own `MIX_TEST_PARTITION`, and asked for slots
  # longest first. A lane with no file is dropped; the :machine_global lane takes only
  # the files tagged so, by name rather than `--only`, so a tier that is off stays off,
  # and leaves three slots to the other lanes.
  defp affected_lanes(selection) do
    partitions = test_partitions()
    lanes = base_lanes()
    dirs = lanes |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
    store = Ops.TestClosure.Store.default(".")

    durations = %{
      machine_global: Ops.TestClosure.Store.durations(store, :machine_global),
      plain: Ops.TestClosure.Store.durations(store, :plain)
    }

    case Enum.reject(selection.tests, fn test ->
           Enum.any?(dirs, &String.starts_with?(test, &1 <> "/"))
         end) do
      [] -> :ok
      orphans -> Mix.raise("no lane runs these selected files:\n  " <> Enum.join(orphans, "\n  "))
    end

    files =
      Map.new(
        test_closure().lane_files(lanes, selection, tier_registry().held(".", selection.tests))
      )

    held =
      tier_registry().gate([])
      |> Enum.map(&elem(&1, 0))
      |> Enum.uniq()
      |> Enum.flat_map(&["--exclude", "#{&1}"])

    Enum.flat_map(lanes, fn {name, app_dir, args, env} ->
      files = files[name]

      {count, args, tier} =
        case name do
          "axonn-machine-global" ->
            {min(machine_global_partitions(partitions), max(lanes_at_once() - 3, 1)), held,
             :machine_global}

          name when name in ["axonn", "axonn_web"] ->
            {partitions, args ++ held, :plain}

          _ ->
            {1, args ++ held, :plain}
        end

      count = min(count, length(files))

      if count == 0 do
        []
      else
        groups = split(files, app_dir, durations[tier], count)

        for {{predicted, files}, index} <- Enum.with_index(groups, 1) do
          lane = if count == 1, do: name, else: "#{name}-#{index}of#{count}"

          Mix.shell().info(
            "  #{lane}: #{length(files)} files, predicted #{div(predicted, 1000)} s"
          )

          lane_args =
            if count == 1,
              do: args ++ files,
              else: args ++ ["--max-cases", "#{lane_max_cases()}" | files]

          lane_env = if count == 1, do: env, else: [{"MIX_TEST_PARTITION", "#{index}"} | env]

          {predicted, {lane, app_dir, lane_args, lane_env}}
        end
      end
    end)
    |> test_closure().longest_first(Ops.TestClosure.Store.durations(store, :lane))
  end

  defp split(files, app_dir, durations, count) do
    durations =
      for {test, ms} <- durations, into: %{}, do: {Path.relative_to(test, app_dir), ms}

    affected = test_closure()
    weighted = affected.async_weighted(durations, files, app_dir, lane_max_cases())
    affected.balanced(files, weighted, count)
  end

  defp side_by_side_lanes(args) do
    partitions = test_partitions()
    lanes = base_lanes()

    if args == [] do
      Enum.flat_map(lanes, fn
        {"axonn-machine-global", _app_dir, _args, _env} = lane ->
          partitioned(lane, machine_global_partitions(partitions))

        {name, _app_dir, _args, _env} = lane when name in ["axonn", "axonn_web"] ->
          partitioned(lane, partitions)

        lane ->
          [lane]
      end)
      |> Enum.sort_by(fn {name, _app_dir, _args, _env} ->
        not String.starts_with?(name, "axonn-machine-global")
      end)
    else
      lanes
      |> Enum.map(fn {name, app_dir, _args, env} -> {name, app_dir, args, env} end)
      |> Enum.uniq_by(fn {_name, app_dir, _args, _env} -> app_dir end)
    end
  end

  # One lane per ExUnit partition. Each is its own `mix test`, so its own Postgres
  # container and, from `MIX_TEST_PARTITION` in `config/test.exs`, its own ports. A
  # partition excludes :machine_global (`test_helper.exs`) unless its lane asks for it.
  defp partitioned(lane, 1), do: [lane]

  defp partitioned({name, app_dir, args, env}, count) do
    for index <- 1..count do
      {"#{name}-#{index}of#{count}", app_dir,
       args ++ ["--partitions", "#{count}", "--max-cases", "#{lane_max_cases()}"],
       [{"MIX_TEST_PARTITION", "#{index}"} | env]}
    end
  end

  # ExUnit's default is two cases a scheduler, which a dozen lanes at once multiply past
  # what the host can run: budgets measured on an idle host then fail on load alone.
  defp lane_max_cases, do: max(div(System.schedulers_online(), 2), 2)

  # The :machine_global lanes are the run's longest and wait on containers more than
  # they compute, so they split half again as far.
  defp machine_global_partitions(1), do: 1
  defp machine_global_partitions(partitions), do: div(partitions * 3, 2)

  defp test_partitions do
    case Integer.parse(System.get_env("AXONN_TEST_PARTITIONS", "")) do
      {count, ""} when count > 0 -> count
      _unset -> 4
    end
  end

  # A heartbeat a minute, so a long silent suite does not read as a hang.
  defp await_side_by_side([], _started, done), do: done

  defp await_side_by_side(pending, started, done) do
    results =
      pending
      |> Enum.map(fn {_app, task} -> task end)
      |> Task.yield_many(60_000)
      |> Map.new()

    {finished, running} = Enum.split_with(pending, fn {_app, task} -> results[task] != nil end)

    done =
      done ++
        Enum.map(finished, fn {app, task} ->
          case results[task] do
            {:ok, status} -> {app, status}
            {:exit, reason} -> {app, reason}
          end
        end)

    unless running == [] do
      elapsed = System.monotonic_time(:second) - started

      Mix.shell().info(
        "  [#{elapsed}s] still running: #{Enum.map_join(running, ", ", &elem(&1, 0))}"
      )
    end

    await_side_by_side(running, started, done)
  end

  defp report_side_by_side(lane, log, 0) do
    Mix.shell().info("  #{lane}: #{result_line(log)}")
  end

  defp report_side_by_side(lane, log, status) do
    Mix.shell().error("  #{lane} FAILED (#{inspect(status)}), full log at #{log}\n")
    Mix.shell().error(failure_excerpt(log))
  end

  @result_line ~r/^(Result:|Finished in |\d+ (doctests?, )?(propert(y|ies), )?tests?, \d+ failures?)/

  defp result_line(log) do
    log
    |> File.stream!()
    |> Enum.filter(&Regex.match?(@result_line, &1))
    |> List.last()
    |> case do
      nil -> "green, but printed no result line -- see #{log}"
      line -> String.trim(line)
    end
  end

  # From the first numbered failure onward.
  defp failure_excerpt(log) do
    lines = log |> File.stream!() |> Enum.to_list()

    excerpt =
      case Enum.find_index(lines, &Regex.match?(~r/^\s+1\) (test|property|doctest)/, &1)) do
        nil -> Enum.take(lines, -60)
        index -> Enum.slice(lines, index, 200)
      end

    excerpt |> Enum.join() |> String.replace_invalid()
  end

  defp gates(_args, gate), do: apply(load_gates(), :main, [[gate]])
  defp gates_check(args), do: apply(load_gates(), :check_main, [args])
  defp gates_fix(args), do: apply(load_gates(), :fix, [args])

  defp docs_rules(args) do
    if !Code.ensure_loaded?(Ops.DocRules), do: Code.require_file("ops/lib/doc_rules.ex", __DIR__)
    apply(Ops.DocRules, :main, [args])
  end

  defp tests_outcomes(args) do
    if !Code.ensure_loaded?(Ops.TestOutcomes),
      do: Code.require_file("ops/lib/test_outcomes.ex", __DIR__)

    apply(Ops.TestOutcomes, :main, [args])
  end

  defp package_surface(args) do
    if !Code.ensure_loaded?(Ops.PackageSurface),
      do: Code.require_file("ops/lib/package_surface.ex", __DIR__)

    apply(Ops.PackageSurface, :main, [args])
  end

  defp load_gates do
    if !Code.ensure_loaded?(Ops.Gates), do: Code.require_file("ops/lib/gates.ex", __DIR__)
    Ops.Gates
  end

  defp usage_rules do
    [
      file: "CLAUDE.md",
      # rules to include directly in CLAUDE.md
      usage_rules: [
        # Ash and Phoenix rules reach a session through the skills below, not all ~100KB
        # every time; `sub_rules: []` drops the generic `:elixir` and `:otp` rules.
        {:usage_rules, sub_rules: []}
      ],
      skills: [
        location: ".claude/skills",
        # build skills that combine multiple usage rules
        build: [
          "ash-framework": [
            description:
              "Use this skill working with Ash Framework or any of its extensions. Always consult this when making any domain changes, features or fixes.",
            usage_rules: [:ash, ~r/^ash_/]
          ],
          "phoenix-framework": [
            description:
              "Use this skill working with Phoenix Framework. Consult this when working with the web layer, controllers, views, liveviews etc.",
            usage_rules: [:phoenix, ~r/^phoenix_/]
          ],
          "axonn-framework": [
            description:
              "Use this skill building on the Axonn framework: pipelines and flows, checks, tools, seams, tenant-isolated Ash resources, the tenant scope, the platform services (tenancy, accounts, billing, metering, storage, effects, webhooks), model access, the generators, payments and the test kit.",
            usage_rules: [
              :axonn_engine,
              :axonn_resource,
              :axonn_platform,
              :axonn_model_access,
              :axonn_gen,
              :axonn_payments,
              :axonn_test_kit
            ]
          ]
        ]
      ]
    ]
  end
end
