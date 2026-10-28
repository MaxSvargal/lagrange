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
      {:axonn_ops, path: "ops", only: [:dev, :test], runtime: false, env: Mix.env()},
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
        applications: [
          opentelemetry_exporter: :permanent,
          opentelemetry: :temporary,
          axonn: :permanent,
          axonn_web: :permanent,
          axonn_admin: :permanent
        ],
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
      precommit: ["gatehouse.run precommit"],
      prepush: ["gatehouse.run prepush"],
      # Each layer's domains against its own snapshots and migrations (`platform/FR-047`).
      "ash.codegen": [&in_axonn("ash.codegen", &1)],
      "ecto.migrate": [&in_axonn("ecto.migrate", &1)],
      "ecto.rollback": [&in_axonn("ecto.rollback", &1)],
      "ecto.migrations": [&in_axonn("ecto.migrations", &1)],
      "ecto.setup": [&in_axonn("ecto.setup", &1)],
      "ecto.reset": [&in_axonn("ecto.reset", &1)],
      # The gate table in docs/agents/gates.md against `Ops.Gates`; `--write` regenerates it.
      "gates.check": ["gatehouse.table"],
      # Each rule in CLAUDE.md and docs/agents cites its check or counts as unenforced.
      "docs.rules": ["gatehouse.doc_rules"],
      # Each package's surface against its baseline (`platform/FR-040`); `--write` rewrites it.
      package_surface: [&package_surface/1],
      # Runs precommit, then the mechanical fix of each failed step; never raises a ceiling.
      fix: ["gatehouse.fix"],
      # Every suite in lanes at once, the first three in partitions: apps/axonn less
      # :machine_global, :machine_global, apps/axonn_web with the browser tier required and
      # :a11y and :soak on, then every other app and package with a test suite.
      # `--full` records passes and fails on a closure miss (`testing/FR-004`).
      "test.lanes": ["gatehouse.lanes"],
      # A bare `mix test` runs the gate tooling's own suite in `ops/` too (`verification/FR-084`).
      test: [&ops_test/1, "test"],
      # The tests whose closure changed, in the same lanes (`testing/FR-002`).
      "test.affected": ["gatehouse.affected"],
      # Open changes' contract graders, all or the named change ids.
      "test.contracts": [&lane_set(&1, "contracts")],
      "test.tiers": [&lane_set(&1, "tiers")],
      # The quarantined tests, report-only: never fails (`testing/FR-050`).
      "test.quarantine": ["gatehouse.quarantine"],
      # The slowest recorded files, or with `--tests` the slowest tests (`testing/FR-050`).
      "test.durations": ["gatehouse.durations"],
      # Fills the test-generated apps' dependency cache from the registry (`testing/FR-042`).
      "test.generated_deps": [&generated_deps/1],
      # Real model calls; on request or the `live` gate, never precommit or prepush.
      "test.live": [&lane_set(&1, "live")],
      # Every property at the nightly profile (`verification/FR-019`).
      "test.properties": [&lane_set(&1, "properties")],
      # On demand only, never a gate step (`verification/FR-020`).
      mutate: ["gatehouse.mutate"],
      "openspec.ids.check": ["gatehouse.openspec.ids"],
      "openspec.status.check": ["gatehouse.openspec.status"],
      "openspec.id.next": ["gatehouse.openspec.id_next"],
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

  defp generated_deps(_args) do
    Mix.Task.run("loadpaths")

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

  defp ops_test(_args) do
    if System.argv() == ["test"] do
      case System.cmd("mix", ["test"], cd: "ops", env: [{"MIX_ENV", "test"}], into: IO.stream()) do
        {_, 0} -> :ok
        {_, status} -> Mix.raise("mix test in ops exited with #{status}")
      end
    end
  end

  defp lane_set(args, name), do: Mix.Task.run("gatehouse.lanes", ["--set", name | args])

  defp package_surface(args) do
    Mix.Task.run("loadpaths")
    apply(Gatehouse.PackageSurface, :main, [args])
    apply(Ops.KitSurface, :main, [])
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
              :lagrange_engine,
              :lagrange_resource,
              :lagrange_platform,
              :lagrange_model_access,
              :lagrange_gen,
              :lagrange_payments,
              :lagrange_test_kit
            ]
          ]
        ]
      ]
    ]
  end
end
