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
        verify: :test,
        "openspec.check": :test,
        "axonn.test.db": :test
      ]
    ]
  end

  # Dependencies can be Hex packages:
  #
  #   {:mydep, "~> 0.3.0"}
  #
  # Or git/path repositories:
  #
  #   {:mydep, git: "https://github.com/elixir-lang/mydep.git", tag: "0.1.0"}
  #
  # Type "mix help deps" for more examples and options.
  #
  # Dependencies listed here are available only for this project
  # and cannot be accessed from applications inside the apps/ folder.
  defp deps do
    [
      {:ecto, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash, "~> 3.0"},
      {:usage_rules, "~> 1.0", only: [:dev]},
      # Required to run "mix format" on ~H/.heex files from the umbrella root
      {:phoenix_live_view, ">= 0.0.0"},
      # Same reason, for Spark DSL files. `apps/axonn` formats with
      # `Spark.Formatter`, which raises without `sourceror` -- and `mix precommit`
      # declares `preferred_envs: [precommit: :test]`, where the root would have
      # none (`usage_rules` is `:dev` only; `igniter` lives in `apps/axonn`).
      #
      # ⚠️ A missing `sourceror` hides behind a warm cache: plain `mix format`
      # skips files its manifest already records. Any edit to a Spark DSL file,
      # or a fresh checkout, makes `mix precommit` fail on `format` **before
      # running a single test**, every time.
      #
      # ⚠️ No `only:`, and it cannot have one: `rewrite` is a runtime dependency
      # of `apps/axonn` (materialization stages its file set with it) and
      # depends on `sourceror` unrestricted. An `only:` here narrower than a
      # dependency's own is a hard `mix` error -- "does not match the :only
      # option calculated for deps/rewrite" -- in every environment, not just
      # the one it excludes.
      {:sourceror, ">= 0.0.0"},

      # Foundry Studio reads this project by running `mix
      # foundry.project.context` inside it, so the task has to be a task this
      # project can run -- which is what the dependency buys, and all it buys.
      # No Axonn code calls into it.
      #
      # ⚠️ `runtime: false` and `only: [:dev]`. It brings `spark_meta`,
      # `spark_lint`, `ex_tracer` and `scenario_tracer`, none of which belong in
      # a release, and a dev tool that boots with the application is a dev tool
      # that can take production down.
      {:foundry, "~> 0.4.0", hex: :foundry_stack, only: [:dev], runtime: false}
    ]
  end

  # ⚠️ An umbrella has no default release, and the failure is at the wrong end
  # of the process: `mix release` in an umbrella raises "Umbrella projects
  # require releases to be explicitly defined" -- so the first person to try
  # assembling one discovers the project was never releasable, having already
  # built the image around the assumption that it was.
  #
  # `axonn_web` is named rather than `axonn` because the web app depends on the
  # domain app: naming the leaf pulls the whole graph, and naming the root
  # would ship a release with no endpoint. `ash_sandbox` arrives the same way,
  # through `axonn`.
  #
  # `sandbox_gateway` is deliberately absent -- there is no separate gateway
  # release (the owner confirmed none is planned) and its live half moves under
  # `Axonn.Routing`.
  defp releases do
    [
      axonn: [
        applications: [axonn: :permanent, axonn_web: :permanent],
        include_executables_for: [:unix],
        steps: [:assemble, &strip_dev_seeds/1, &write_sandbox_boot/1]
      ]
    ]
  end

  # `deployment/FR-005/S2`: `priv/repo/seeds.exs` creates a development account
  # with a known password, and `:assemble` copies an application's `priv`
  # verbatim -- so without this step every production release carried it, one
  # `bin/axonn eval` away from running. It is removed from the assembled tree
  # rather than moved out of `priv`, because `mix ecto.setup` finds it there.
  defp strip_dev_seeds(release) do
    for seeds <- Path.wildcard(Path.join(release.path, "lib/*/priv/repo/seeds.exs")) do
      File.rm!(seeds)
    end

    release
  end

  # ⚠️ Without this no sandbox boots from a release. The sandbox node dies with
  # `{'cannot get bootfile', '<release>/bin/start.boot'}` and the handoff
  # reports `{:boot_failed, {:exit_status, 1}}`.
  #
  # `ex_sandbox` launches the sandbox as a bare `erlexec` with `BINDIR` pointed
  # at the release's ERTS and no `-boot`, so the runtime takes its default,
  # `$ROOTDIR/bin/start.boot`. An OTP install has that file; a Mix release keeps
  # its boot files under `releases/<vsn>/` and has none there. Tests launch from
  # an OTP install, so no test sees this.
  #
  # Mix's own `start_clean` is not a substitute. It resolves paths through
  # `$RELEASE_LIB`, which needs a `-boot_var` the launcher never passes, and it
  # puts every release application -- the platform's own code included -- on
  # the sandbox's code path. This one boots kernel and stdlib only, which is
  # what the default boot of a plain `erl` does, and `ex_sandbox` adds Elixir
  # with `-pa` itself. `$ROOT` is the release root inside the sandbox too,
  # because `BINDIR` sits under it and the launcher binds it read-only.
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

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  #
  # Aliases listed here are available only for this project
  # and cannot be accessed from applications inside the apps/ folder.
  defp aliases do
    [
      # run `mix setup` in all child apps
      setup: [&install_git_hooks/1, "cmd mix setup"],
      # The product, on every commit. Process checks run per push: `openspec.check`.
      # Reasoning and measurements: docs/agents/conventions.md, "Gates".
      precommit: [
        # Check forms only: `format` and `deps.unlock --unused` mutate and exit 0.
        "compile --warnings-as-errors",
        "deps.unlock --check-unused",
        # `scoped/2` runs a step on the changed files, or skips it when the diff
        # cannot affect it; `prepush` runs each of these whole.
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
        # studio/FR-189: a reworded msgid must be re-extracted.
        &scoped(&1, "gettext"),
        # Derived-zone drift; the next sync would overwrite a hand edit without trace.
        "openspec.ash.sync --check"
      ],
      # What `.githooks/pre-push` runs for trunk: precommit's cheap half, process, suites.
      prepush: [
        "compile --warnings-as-errors",
        "deps.unlock --check-unused",
        "format --check-formatted",
        &check_frozen_corpus/1,
        # precommit's diff-scoped steps, over the whole tree.
        "axonn_web.assets.stale",
        "design.vendor_tailwind --check",
        "design.lint",
        "lint.comments",
        &check_gettext_extracted/1,
        "openspec.ash.sync --check",
        # Every OpenSpec and docs process check, over one read of openspec/.
        "openspec.check",
        # A fault-injection target list naming nothing any more fails here.
        "mutants.sweep --check-targets",
        # Medium confidence or above; reviewed false positives live in .sobelow-skips.
        "cmd --app axonn mix sobelow --skip --exit medium",
        # Both apps at once, less the :machine_global tier.
        &test_side_by_side/1
      ],
      # T0: the loop's gate 30. Gate 10 has just run the compiler, and the
      # loop runs the suites scoped as `verify.change` (gate 50).
      verify: [
        "format --check-formatted",
        "deps.unlock --check-unused",
        "openspec.ash.sync --check",
        # Every OpenSpec and docs process check, mutants.check included.
        "openspec.check"
      ]
    ]
  end

  # `.githooks/pre-push` runs `mix prepush`, but git only looks there once
  # `core.hooksPath` says so, and that is per-clone configuration rather than
  # anything a checkout carries. Putting it in `setup` means the gate arrives
  # with the dependencies instead of with a paragraph in a README that a new
  # clone -- or an agent in a fresh worktree -- has no reason to read.
  defp install_git_hooks(_args) do
    case System.cmd("git", ["config", "core.hooksPath", ".githooks"], stderr_to_stdout: true) do
      {_, 0} ->
        Mix.shell().info(
          "git core.hooksPath -> .githooks (commit-msg checks the message, pre-push runs `mix prepush` for main or `mix openspec.check`)"
        )

      {output, status} ->
        # Not a raise. A source tarball or a vendored copy is not a git
        # checkout, and `mix setup` there should still install dependencies.
        Mix.shell().info([
          :yellow,
          "could not set core.hooksPath (git exited #{status}); pre-push gate not installed\n",
          output
        ])
    end
  end

  # Principle VIII keeps two spaces and never one: `openspec/specs/`
  # is how the system behaves, `openspec/changes/` is what someone proposes.
  # `docs/legacy/specify/` is neither -- it is the retired Spec Kit corpus, kept
  # for the audit trail. A tree that can still be edited is a second source of
  # truth within a week, and the Mechanism Rule rates an unenforced rule as a
  # proposal to add one, so the freeze is a check rather than a convention.
  # `prepush`'s suite step: `apps/axonn` and `apps/axonn_web` at the same time.
  #
  # A private function and not a `mix` task, because this project has
  # `apps_path` and therefore no root `lib/` for a task module to live in.
  #
  # Each app is run through its OWN `test` alias -- `axonn.test.container` for
  # one, the preflight-plus-asset chain for the other -- by shelling out in that
  # app's directory. Running them in-process is not available: `Mix.Task.run/2`
  # consumes a task key once per project, and both apps would want the same
  # `test` key in the same VM.
  #
  # Output goes to a file per app rather than to the terminal. Two suites
  # writing progress dots to one tty interleave into a transcript where neither
  # app's failure can be read, and the failure is the only part anyone needs.
  # A green app gets its one-line result; a red one gets its log from the first
  # failure onward, plus the path to the whole thing.
  defp test_side_by_side(args) do
    args = if args == [], do: ["--exclude", "machine_global:true"], else: args

    dir = Path.join(System.tmp_dir!(), "axonn-prepush-#{System.system_time(:second)}")
    File.mkdir_p!(dir)

    started = System.monotonic_time(:second)
    Mix.shell().info("Running apps/axonn and apps/axonn_web side by side (#{dir})")

    runs =
      for app <- ~w(axonn axonn_web) do
        log = Path.join(dir, "#{app}.log")

        task =
          Task.async(fn ->
            {_stream, status} =
              System.cmd("mix", ["test" | args],
                cd: Path.join("apps", app),
                # `AXONN_TEST_FRESH_DB`: a full run never shares the reused
                # per-worktree database (`Mix.Tasks.Axonn.Test.Container`).
                env: [{"MIX_ENV", "test"}, {"AXONN_TEST_FRESH_DB", "1"}],
                stderr_to_stdout: true,
                into: File.stream!(log)
              )

            status
          end)

        {app, log, task}
      end

    statuses =
      runs
      |> Enum.map(fn {app, _log, task} -> {app, task} end)
      |> await_side_by_side(started, [])
      |> Map.new()

    Enum.each(runs, fn {app, log, _task} -> report_side_by_side(app, log, statuses[app]) end)

    failed = for {app, status} <- statuses, status != 0, do: app

    unless failed == [] do
      Mix.raise("the suite failed in: #{Enum.join(failed, ", ")}")
    end
  end

  # One heartbeat a minute, naming what is still going. Without it a six-minute
  # step with no output reads as a hang, and the response to a hang is ^C.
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

  defp report_side_by_side(app, log, 0) do
    Mix.shell().info("  apps/#{app}: #{result_line(log)}")
  end

  defp report_side_by_side(app, log, status) do
    Mix.shell().error("  apps/#{app} FAILED (#{inspect(status)}), full log at #{log}\n")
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

  # From the first numbered failure onward. Everything above it is progress
  # output, and everything below is what a person has to read.
  defp failure_excerpt(log) do
    lines = log |> File.stream!() |> Enum.to_list()

    case Enum.find_index(lines, &Regex.match?(~r/^\s+1\) (test|property|doctest)/, &1)) do
      nil -> Enum.join(Enum.take(lines, -60))
      index -> Enum.join(Enum.slice(lines, index, 200))
    end
  end

  # `precommit`'s diff-scoped steps. `Axonn.DiffScope` (apps/axonn/dev) reads
  # the changed files from `Axonn.ChangedFiles`, the list `verify.change`
  # scopes by, and says whether the step can be affected and on which files.
  # Both modules are loaded: `compile` ran earlier in the same alias. When the
  # diff cannot be read, the step runs whole rather than not at all.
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

  defp run_scoped(task, argv), do: Mix.Task.run(task, argv)

  # In the app, not from here: at the umbrella root the task resolves
  # `priv/gettext` against the root and reports every catalogue missing.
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
      # A source tarball is not a git checkout. `install_git_hooks/1` already
      # treats that case as a missing gate rather than an error, and this one
      # has the same shape.
      Mix.shell().info([:yellow, "#{script} not found; frozen corpus check skipped"])
    end
  end

  defp usage_rules do
    # Example for those using claude.
    [
      file: "CLAUDE.md",
      # rules to include directly in CLAUDE.md
      usage_rules: [
        # `:ash` and `:phoenix` are deliberately NOT listed. As `link: :at`
        # entries they put about 64KB -- some 16k tokens -- into every session,
        # and the `references/` trees of the two skills below hold the same
        # files byte-for-byte apart from a 6-line SPDX header. Listed, they are
        # paid for on every session and read on the few that touch a resource
        # or a LiveView.
        #
        # The skills carry them on demand instead. Three things keep them
        # reachable, and none is a hope: each skill's description says to
        # consult it for domain and web-layer work, `docs/agents/conventions.md`
        # requires consulting usage rules before using a dependency's API, and
        # `CLAUDE.md`'s Project guidelines name the two skills by name below
        # the sync marker.
        #
        # `ash_authentication` and `ash_events` are left out for the same
        # reason and about 36KB of it, though both are live (`ash_events` in
        # three Accounts resources).
        #
        # `ash_authentication_phoenix` is absent for a different reason: it
        # ships no `usage-rules.md` (checked in `deps/` at 2.17.2), so naming
        # it would put an empty section in CLAUDE.md and hide that there is
        # nothing to read. Its DSL is covered by the same `~r/^ash_/`.
        # The parent blurb only: how to run `mix usage_rules.docs` and
        # `search_docs`, which is specific to this toolchain. `sub_rules: []`
        # drops `:elixir` and `:otp`, which `usage_rules:all` adds. They are
        # generic language conventions the model already follows, and Anthropic's
        # CLAUDE.md guidance names exactly that as content to leave out
        # (code.claude.com/docs/en/best-practices). They cost 3.9KB of every
        # session.
        {:usage_rules, sub_rules: []}
      ],
      skills: [
        location: ".claude/skills",
        # build skills that combine multiple usage rules
        build: [
          "ash-framework": [
            # The description tells people how to use this skill.
            description:
              "Use this skill working with Ash Framework or any of its extensions. Always consult this when making any domain changes, features or fixes.",
            # Include all Ash dependencies
            usage_rules: [:ash, ~r/^ash_/]
          ],
          "phoenix-framework": [
            description:
              "Use this skill working with Phoenix Framework. Consult this when working with the web layer, controllers, views, liveviews etc.",
            # Include all Phoenix dependencies
            usage_rules: [:phoenix, ~r/^phoenix_/]
          ]
        ]
      ]
    ]
  end
end
