defmodule Axonn.Umbrella.MixProject do
  use Mix.Project

  def project do
    [
      apps_path: "apps",
      version: "0.1.0",
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() == :prod,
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
        "test.lanes": :test,
        "test.affected": :test,
        "test.contracts": :test,
        "test.tiers": :test,
        verify: :test,
        "openspec.check": :test,
        "axonn.test.db": :test,
        "lint.examples": :test,
        "lint.tautology": :test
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
        steps: [:assemble, &strip_dev_seeds/1, &write_sandbox_boot/1]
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

  defp root_relative(path) do
    path |> to_string() |> String.replace_prefix("$RELEASE_LIB/", "$ROOT/lib/") |> to_charlist()
  end

  defp aliases do
    [
      # Installs the git hooks, fetches the root's own deps (`usage_rules`, `foundry`),
      # which no app's `deps.get` reaches, then runs `mix setup` in each app.
      setup: [&install_git_hooks/1, &install_merge_driver/1, "deps.get", "cmd mix setup"],
      # The product, on every commit: docs/agents/gates.md.
      precommit: [
        # Check forms only: `format` and `deps.unlock --unused` mutate and exit 0.
        "compile --warnings-as-errors",
        "deps.unlock --check-unused",
        # `scoped/2`: on the changed files, or skipped when the diff cannot affect it.
        &scoped(&1, "format"),
        # An index read; an append to docs/legacy/ is invisible once folded into later commits.
        &check_frozen_corpus/1,
        # Built bundles against their sources; runs no build, so it can fail.
        &scoped(&1, "assets.stale"),
        # The vendored Tailwind browser build matches `config :tailwind`.
        &scoped(&1, "vendor_tailwind"),
        # Spectrum 2 token rules; runs its own recogniser self-test first.
        &scoped(&1, "design.lint"),
        # Comments state what is true now; history lives in git and archives.
        &scoped(&1, "lint.comments"),
        # A base-template comment states a rule for the generated app, never the platform.
        &scoped(&1, "lint.template_comments"),
        # studio/FR-189: a reworded msgid must be re-extracted.
        &scoped(&1, "gettext"),
        # The editor engine's own `node --test` suite.
        &scoped(&1, "canvas_editor"),
        # verification/FR-009: a changed action has a companion or an untested reason.
        &scoped(&1, "lint.examples"),
        # verification/FR-006: no ensures or expect runs the action it checks.
        &scoped(&1, "lint.tautology"),
        # verification/FR-043: no context edge grows past ops/baselines/domain_graph.tsv.
        &scoped(&1, "domain_graph"),
        # platform/FR-023: no external call or after-commit enqueue from a resource change.
        "effects.check",
        # Derived-zone drift; the next sync would overwrite a hand edit without trace.
        "openspec.ash.sync --check"
      ],
      # What `.githooks/pre-push` runs for trunk: precommit's cheap half, process, suites.
      prepush: [
        # verification/FR-010: the examples formatter fails a duplicate test key here.
        &prepush_env/1,
        "compile --warnings-as-errors",
        # Each kernel package compiles outside the umbrella (`agents/FR-440`, `platform/FR-004`).
        &packages_compile_alone/1,
        "deps.unlock --check-unused",
        "format --check-formatted",
        &check_frozen_corpus/1,
        # precommit's diff-scoped steps, over the whole tree.
        "axonn_web.assets.stale",
        "design.vendor_tailwind --check",
        "design.lint",
        "lint.comments",
        "lint.template_comments",
        &check_gettext_extracted/1,
        &canvas_editor_tests/1,
        "lint.examples",
        "lint.tautology",
        &domain_graph/1,
        "effects.check",
        "openspec.ash.sync --check",
        # Every OpenSpec and docs process check, over one read of openspec/.
        "openspec.check",
        # The template lock every generated application starts from, against OSV.
        "sandbox.prewarm_audit",
        # Medium confidence or above; reviewed false positives live in .sobelow-skips.
        "cmd --app axonn mix sobelow --skip --exit medium",
        # The test files with no recorded pass, in the lanes below (`testing/FR-003`).
        &test_affected/1,
        # The graders of every open change; promotion at archive is unchanged.
        &test_contracts/1,
        # The tiers no default run includes, with their real dependencies.
        &test_tiers/1
      ],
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
      test_side_by_side(side_by_side_lanes(args -- ["--full"]), selection)
    else
      test_side_by_side(side_by_side_lanes(args), nil)
    end
  end

  defp test_affected(args) do
    case test_closure().select(File.cwd!(), args) do
      :none ->
        :ok

      {:run, selection} ->
        Mix.Task.run("compile")
        test_side_by_side(affected_lanes(selection), selection)
    end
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
  # no scenario names. `changes` narrows the run to those change ids.
  defp contract_lanes(changes) do
    env = lane_env()
    apps = contract_apps()

    "openspec/changes/*/contract/**/*_test.exs"
    |> Path.wildcard()
    |> Enum.filter(fn path ->
      changes == [] or Enum.at(Path.split(path), 2) in changes
    end)
    |> Enum.group_by(&Map.get(apps, &1, "axonn"))
    |> Enum.sort()
    |> Enum.map(fn {app, files} ->
      dir = "apps/" <> app
      app_env = if app == "axonn_web", do: web_env(env), else: env
      {"contracts-" <> app, dir, Enum.map(files, &("../../" <> &1)), app_env}
    end)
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
    unless linux_host?() do
      Mix.shell().info(
        "linux_bind_mount: not run, this host is not Linux and its Docker VM remaps uids across a bind mount"
      )
    end

    Mix.Task.run("compile")
    test_side_by_side(tier_lanes(), nil)
  end

  # The tiers no default run includes (`docs/agents/testing.md`, "Tiers"), each with
  # the switch that turns it on; :integration_caddy runs in its compose harness.
  defp tier_lanes do
    env = lane_env()
    cli = {"AXONN_INTEGRATION_CLI", "1"}

    [
      {"tier-integration_cli", "apps/axonn", ["--only", "integration_cli"], [cli | env]},
      {"tier-integration_cli-web", "apps/axonn_web", ["--only", "integration_cli"],
       [cli | web_env(env)]},
      {"tier-integration_reference", "apps/axonn", ["--only", "integration_reference"],
       [{"AXONN_INTEGRATION_REFERENCE", "1"} | env]},
      {"tier-stripe_live", "apps/axonn", ["--only", "stripe_live"],
       [{"AXONN_INTEGRATION_STRIPE", "1"} | env]},
      {"tier-integration_caddy", ".", {:script, "docker/run-routing-tests.sh"}, []}
    ] ++
      if linux_host?(),
        do: [
          {"tier-linux_bind_mount", "apps/axonn", ["--only", "linux_bind_mount"],
           [{"AXONN_MACHINE_GLOBAL", "1"} | env]}
        ],
        else: []
  end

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
  # failure. A `selection` adds the recorder (`AXONN_TEST_PASSES`) to every lane.
  defp test_side_by_side(lanes, selection) do
    lanes =
      if selection,
        do:
          Enum.map(lanes, fn {n, d, a, env} ->
            {n, d, a, [{"AXONN_TEST_PASSES", selection.run} | env]}
          end),
        else: lanes

    dir = Path.join(System.tmp_dir!(), "axonn-prepush-#{System.system_time(:second)}")
    File.mkdir_p!(dir)

    started = System.monotonic_time(:second)
    Mix.shell().info("Running #{Enum.map_join(lanes, ", ", &elem(&1, 0))} side by side")

    slots = spawn_link(fn -> lane_slots(lanes_at_once(), :queue.new()) end)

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

        task =
          Task.async(fn ->
            send(slots, {:take, self()})

            receive do
              :slot -> :ok
            end

            # The shell writes the log itself: a process a test left behind then holds a
            # file, not a pipe this task would wait on after `mix test` has exited.
            {_out, status} =
              System.cmd(
                "/bin/sh",
                ["-c", ~S(exec "$@" >"$0" 2>&1), log | command],
                cd: app_dir,
                env: [{"TMPDIR", tmp <> "/"} | env]
              )

            send(slots, :give)
            status
          end)

        {name, log, task}
      end

    statuses =
      runs
      |> Enum.map(fn {name, _log, task} -> {name, task} end)
      |> await_side_by_side(started, [])
      |> Map.new()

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

  # Lanes past `lanes_at_once/0` wait their turn, first asked first started; the
  # :machine_global lanes, the longest, are asked first.
  defp lane_slots(free, waiting) do
    receive do
      {:take, lane} when free > 0 ->
        send(lane, :slot)
        lane_slots(free - 1, waiting)

      {:take, lane} ->
        lane_slots(free, :queue.in(lane, waiting))

      :give ->
        case :queue.out(waiting) do
          {{:value, lane}, waiting} ->
            send(lane, :slot)
            lane_slots(free, waiting)

          {:empty, waiting} ->
            lane_slots(free + 1, waiting)
        end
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
  # that compiled there would pull modules from under the lanes already running.
  defp compiled("apps/" <> _app), do: ["--no-compile"]
  defp compiled(_own_build), do: []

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
    end)
  end

  defp lane_env, do: [{"MIX_ENV", "test"}, {"AXONN_TEST_FRESH_DB", "1"}]

  defp web_env(env),
    do: env ++ [{"AXONN_REQUIRE_BROWSER", "1"}, {"AXONN_A11Y", "1"}, {"AXONN_SOAK", "1"}]

  defp test_dirs do
    "{apps,packages}/*/test/test_helper.exs"
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.dirname() |> Path.dirname()))
    |> Enum.sort()
  end

  # The selected files of each lane's app, split across as many lanes as its partitions,
  # each lane its own `MIX_TEST_PARTITION`. A lane with no file is dropped; the
  # :machine_global lane takes only the files tagged so.
  defp affected_lanes(selection) do
    partitions = test_partitions()
    lanes = base_lanes()
    dirs = lanes |> Enum.map(&elem(&1, 1)) |> Enum.uniq()

    case Enum.reject(selection.tests, fn test ->
           Enum.any?(dirs, &String.starts_with?(test, &1 <> "/"))
         end) do
      [] -> :ok
      orphans -> Mix.raise("no lane runs these selected files:\n  " <> Enum.join(orphans, "\n  "))
    end

    Enum.flat_map(lanes, fn {name, app_dir, args, env} ->
      files =
        for test <- selection.tests,
            String.starts_with?(test, app_dir <> "/"),
            name != "axonn-machine-global" or MapSet.member?(selection.machine_global, test),
            do: Path.relative_to(test, app_dir)

      count =
        case name do
          "axonn-machine-global" -> machine_global_partitions(partitions)
          name when name in ["axonn", "axonn_web"] -> partitions
          _ -> 1
        end
        |> min(length(files))

      case count do
        0 ->
          []

        1 ->
          [{name, app_dir, args ++ files, env}]

        count ->
          files
          |> Enum.with_index()
          |> Enum.group_by(fn {_file, i} -> rem(i, count) end, &elem(&1, 0))
          |> Enum.map(fn {index, files} ->
            {"#{name}-#{index + 1}of#{count}", app_dir,
             args ++ ["--max-cases", "#{lane_max_cases()}" | files],
             [{"MIX_TEST_PARTITION", "#{index + 1}"} | env]}
          end)
      end
    end)
    |> Enum.sort_by(fn {name, _app_dir, _args, _env} ->
      not String.starts_with?(name, "axonn-machine-global")
    end)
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

  # `precommit`'s diff-scoped steps (`Axonn.DiffScope`); an unreadable diff runs a step whole.
  defp scoped(_args, step) do
    plan =
      case Axonn.ChangedFiles.list("HEAD") do
        {:ok, paths} -> Axonn.DiffScope.plan(step, paths)
        {:error, _} -> {:run, []}
      end

    case plan do
      :skip -> Mix.shell().info("#{step}: skipped, the diff touches nothing it reads")
      {:run, argv} -> run_scoped(step, argv)
    end
  end

  defp run_scoped("gettext", _argv), do: check_gettext_extracted([])
  defp run_scoped("format", argv), do: Mix.Task.run("format", ["--check-formatted" | argv])
  defp run_scoped("assets.stale", _argv), do: Mix.Task.run("axonn_web.assets.stale", [])

  defp run_scoped("vendor_tailwind", _argv),
    do: Mix.Task.run("design.vendor_tailwind", ["--check"])

  defp run_scoped("canvas_editor", _argv), do: canvas_editor_tests([])
  defp run_scoped("domain_graph", _argv), do: domain_graph([])
  defp run_scoped(task, argv), do: Mix.Task.run(task, argv)

  defp domain_graph(_args),
    do: Mix.Task.rerun("run", ["--no-start", "ops/scripts/domain_graph.exs", "--check"])

  defp prepush_env(_args), do: System.put_env("AXONN_PREPUSH", "1")

  defp canvas_editor_tests(_args) do
    package = Path.expand("packages/canvas-editor", __DIR__)
    tests = Path.wildcard(Path.join(package, "test/*.test.js"))

    case System.cmd("node", ["--test" | tests], cd: package, stderr_to_stdout: true) do
      {_output, 0} -> Mix.shell().info("canvas_editor: #{length(tests)} test files green")
      {output, _status} -> Mix.raise("canvas_editor: node --test failed\n" <> output)
    end
  end

  defp packages_compile_alone(_args) do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.expand("deps", __DIR__)}]

    for package <- ["axonn_engine_contract", "axonn_resource"] do
      case System.cmd("mix", ["compile", "--warnings-as-errors"],
             cd: Path.expand("packages/" <> package, __DIR__),
             env: env,
             stderr_to_stdout: true
           ) do
        {_output, 0} -> Mix.shell().info("#{package}: compiles alone")
        {output, _status} -> Mix.raise("#{package}: compile failed\n" <> output)
      end
    end
  end

  # In the app: from the umbrella root, `priv/gettext` resolves against the root.
  defp check_gettext_extracted(_args) do
    case System.cmd("mix", ["gettext.extract", "--check-up-to-date"],
           cd: "apps/axonn_web",
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("""
        #{output}
        Run `mix gettext.extract --merge` in apps/axonn_web, then translate
        the new msgids in priv/gettext/ru/LC_MESSAGES.
        """)
    end
  end

  defp check_frozen_corpus(_args) do
    script = "ops/scripts/check-frozen-corpus.sh"

    if File.exists?(script) do
      case System.cmd(Path.expand(script), [], stderr_to_stdout: true) do
        {_, 0} -> :ok
        {output, _} -> Mix.raise(output)
      end
    else
      # A source tarball has no script: a missing gate, as in `install_git_hooks/1`.
      Mix.shell().info([:yellow, "#{script} not found; frozen corpus check skipped"])
    end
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
              "Use this skill building on the Axonn framework: pipelines and flows, checks, tools, seams, tenant-isolated Ash resources, the tenant scope, the generators and payments.",
            usage_rules: [:axonn_engine_contract, :axonn_resource, :axonn_kit, :axonn_payments]
          ]
        ]
      ]
    ]
  end
end
