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
      preferred_envs: [precommit: :test, prepush: :test, verify: :test]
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
      # Same reason, for Spark DSL files. `017` T001 switched `apps/axonn` to
      # `Spark.Formatter`, which raises without `sourceror` -- and `mix precommit`
      # declares `preferred_envs: [precommit: :test]`, where the root had none
      # (`usage_rules` is `:dev` only; `igniter` lives in `apps/axonn`).
      #
      # ⚠️ It stayed hidden because plain `mix format` skips files its manifest
      # already records, so a warm cache passes. Any edit to a Spark DSL file, or
      # a fresh checkout, made `mix precommit` fail on `format` **before running a
      # single test** -- measured 5/5, and not intermittent.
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

  # ⚠️ Without this no sandbox boots from a release. MEASURED 2026-09-21 on the
  # production host, first fullstack handoff:
  #
  #     Runtime terminating during boot ({'cannot get bootfile',
  #       '/opt/axonn/releases/20260921T083826Z/bin/start.boot'})
  #     sandbox node failed to boot: {:boot_failed, {:exit_status, 1}}
  #
  # `ex_sandbox` launches the sandbox as a bare `erlexec` with `BINDIR` pointed
  # at the release's ERTS and no `-boot`, so the runtime takes its default,
  # `$ROOTDIR/bin/start.boot`. An OTP install has that file; a Mix release keeps
  # its boot files under `releases/<vsn>/` and has none there. Every test passed
  # because tests launch from an OTP install.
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
      # ⚠️ Every step here is a CHECK, and two of them did not used to be.
      #
      # `mix format` and `mix deps.unlock --unused` are MUTATIONS: they rewrite
      # the tree and exit 0. As gate steps they cannot fail, which is why the
      # `--check-formatted` and `--check-unused` variants exist at all. CI runs
      # this alias on a fresh checkout and throws the working tree away, so with
      # the mutating forms it silently reformatted, silently pruned `mix.lock`,
      # and reported a pass -- unformatted code and unused deps could merge with
      # a green gate and no symptom.
      #
      # `apps/ex_sandbox` and `apps/ash_sandbox` already used
      # `format --check-formatted`; the umbrella root was the only holdout.
      #
      # ⚠️ `test` is NOT here, and its absence is the whole point of the split.
      #
      # This alias is what the `elixir` Claude Code plugin runs on EVERY
      # `git commit` (its `scripts/pre-commit.sh` greps the command and, if a
      # `precommit` alias exists, defers the entire gate to it). With `test` in
      # the list that was a ~3-minute wait per commit, measured, which pushes a
      # developer or an agent toward fewer and larger commits -- the opposite of
      # what a per-commit gate is for. The three checks left here are the ones
      # that are cheap on a warm `_build` and that nothing downstream can
      # recover from: a warning-as-error, an unused lock entry, an unformatted
      # file.
      #
      # `check_frozen_corpus` is the fourth, and it is cheap for the same
      # reason: it compares `git ls-files -s` against a committed manifest, so
      # it costs an index read rather than a tree walk. It is here rather than
      # in `prepush` because the edit it guards against -- one more paragraph
      # appended to the frozen Spec Kit corpus -- is made at commit time and is
      # invisible by the time a branch is pushed.
      #
      # `openspec.ash.sync --check` is the fifth, and it closes
      # `TODO(SYNC_CHECK_III)`: Principle III's exclusivity clause
      # -- the DSL is the source of truth for structure, prose carries only the
      # residue -- was review-enforced from 2.0.0, which the Mechanism Rule
      # rates as the weaker form. It costs an introspection pass over the
      # domains that have a seeded capability, on an already-compiled tree.
      #
      # Derived-zone drift is not something a later step recovers from, because
      # the next `sync` overwrites the hand edit silently and leaves no trace
      # that it did. That is also why it sits at commit time rather than in
      # `prepush`: a derived region goes stale in the commit that changes the
      # resource, and by push time the diff that would have explained it is
      # several commits back.
      precommit: [
        "compile --warnings-as-errors",
        "deps.unlock --check-unused",
        "format --check-formatted",
        &check_frozen_corpus/1,
        &check_openspec_changes/1,
        # The other half of the same question: `check_openspec_changes/1` asks
        # whether every directory under `openspec/changes/` is a change at all,
        # this asks whether every change and every capability spec in the tree
        # still parses. It is here rather than in `prepush` for the reason the
        # two around it are -- a delta that names a requirement the spec does
        # not hold, or a scenario heading that lost its `#### Scenario:` prefix,
        # is a defect in the diff being written, and by push time the commit
        # that would explain it is several commits back.
        #
        # ⚠️ ERROR level only: no `--strict`. MEASURED 2026-09-11 across the
        # whole tree, `--strict` turns eleven RFC-2119 WARNINGs into failures,
        # every one of them a requirement whose obligation is carried by a
        # declared Ash fact rather than by a SHALL in its prose -- which is
        # Principle III working, not eleven defects. A gate that is red on the
        # day it lands over changes that are still in flight is one people
        # learn to pass with `--no-verify`.
        &check_openspec_validity/1,
        # The half of requirement identity `openspec validate` cannot see: it
        # grades ONE change at a time and matches requirements by TITLE, so two
        # changes ADDing `studio/FR-058` under two different titles both
        # validate clean and the spec ends up holding the id twice. MEASURED
        # 2026-09-11: 29 ids are claimed that way today, none of them failing
        # validation. A ceiling rather than a wall, for the reason above -- the
        # claimants are in-flight changes belonging to other people.
        "openspec.ids.check",
        # And the half of a change's state that no validator reads at all.
        # MEASURED 2026-09-11 across 92 unarchived changes: 61 said `draft`
        # while 49 of them had every task ticked, 3 said `proposed` and 1
        # `complete` -- words the vocabulary in `docs/agents/triage-labels.md`
        # does not contain. `--fix` repaired 56 of those mechanically; the 12
        # that say nothing at all are somebody's to write and sit under
        # `openspec/missing-status.ceiling`.
        "openspec.status.check",
        # `openspec archive` copies a delta's incident narrative into the living
        # spec verbatim; this keeps the spec to rules and a pointer to the change
        # that holds the story.
        "openspec.evidence --check",
        # OPEN-020, answer C amended. This used to be in `verify` alone, on the
        # argument that a fault-injection record is due at the moment a box is
        # ticked and most commits tick nothing -- so in `precommit` the check
        # would run hundreds of times against an unchanged answer.
        #
        # That argument was right about the cost and wrong about the
        # consequence. MEASURED 2026-09-11: `mix verify` is run by nothing --
        # `precommit` and `prepush` both omitted this step, and
        # `.githooks/pre-push` runs `prepush` only for pushes to `main` -- so
        # the count grew from 440 to 1109 with nobody watching, and the first
        # person to look had 669 unrecorded ticks across 90-odd changes to
        # answer for. A gate that is cheap and runs against an unchanged answer
        # costs a file read. A gate that runs nowhere costs that.
        #
        # It reads `tasks.md` and nothing else: no compilation, no database, no
        # network. It stays in `verify` as well, which is the agent loop's
        # per-iteration gate and the place a task actually transitions to done.
        "mutants.check",
        &check_contract_test_location/1,
        # Built assets against the sources they are built from. Here and not in
        # the suite, because `apps/axonn_web/mix.exs` runs `assets.build` as a
        # step of its `:test` alias -- a freshness assertion inside the suite
        # grades a build it just caused and can never fail. This step runs no
        # build, so a bundle that is behind its sources is still behind them.
        # A stat sweep over four entry points; see the task for the oracle and
        # for why tailwind is not in it.
        "axonn_web.assets.stale",
        # The other stale asset: the Tailwind browser build a generated app
        # serves, vendored at the version `config :tailwind` pins
        # (`free-the-designer` D4). A bump without a re-vendor fails here.
        "design.vendor_tailwind --check",
        # The design-system rules, which used to be 81 tests in
        # `apps/axonn_web/test` and are now a scan over the same source. They
        # belong at commit time and not in `prepush` for the reason
        # `openspec.ash.sync` does: the violation is in the diff being written,
        # and by push time the change that explains it is several commits back.
        #
        # ⚠️ It runs its own recogniser self-test first, so a rule whose pattern
        # has rotted fails loudly instead of passing everything for ever.
        "design.lint",
        # `studio/FR-189`: a sentence reworded in `axonn_web` but not re-extracted
        # keeps its old msgid in the catalogue, so every reader but an English
        # one reads the new English. Checked at commit time because the reword
        # is in the diff being written. `speak-the-readers-language` 3.2.
        &check_gettext_extracted/1,
        # Doc references that no longer resolve. Here rather than in `prepush`
        # for the reason `openspec.ash.sync` is: a citation rots in the commit
        # that deletes the function it names, and by push time the diff that
        # would explain it is several commits back. A sweep over every doc in
        # the umbrella, and it grades a reference only when it is backticked,
        # fully shaped, and in a paragraph that does not mark itself as history
        # -- see the task's moduledoc for why each of those three is a
        # condition.
        "docs.refs",
        # The same argument one layer out: `docs.refs` reads `@moduledoc` and
        # `@doc`, and a `[text](path)` in a markdown file is invisible to it.
        # Its first run found six links that had pointed at nothing since the
        # commit that wrote them -- see the task's moduledoc, including why a
        # link resolving *outside* the repository root is treated as broken.
        "docs.links",
        "openspec.ash.sync --check"
      ],
      # Where `test` went. `.githooks/pre-push` runs this, so the suite gates
      # the branch rather than each commit on it: a red commit can exist
      # locally, a red *push* cannot. `git config core.hooksPath .githooks` is
      # what installs it -- `mix setup` does that, and a clone that skips it
      # simply has no gate, which is why CI runs the same steps independently
      # (`.github/workflows/ci.yml`) rather than trusting the hook.
      #
      # Not a superset spelled `["precommit", "test"]`: Mix would need
      # `precommit` and `prepush` to agree on an env, and `preferred_envs`
      # already has to name both.
      #
      # ⚠️ `test` here is the SERIAL run, and that is a measured choice rather
      # than the one nobody got round to changing. CI parallelises with
      # `--partitions`, one shard per runner, and the obvious next step is to do
      # the same locally. MEASURED 2026-08-23 on a 14-core host, and it does not
      # pay:
      #
      #   * Four `apps/axonn` partitions concurrently: 40s wall against 132s
      #     serial, green on both attempts. That part works.
      #   * The `:machine_global` remainder cannot join them. It is 83 tests in
      #     67s -- 808ms each, the densest cost in the umbrella -- and
      #     `test_helper.exs` holds it back under partitioning precisely because
      #     it sweeps the whole Postgres CLUSTER. Run alongside, it deleted the
      #     partitions' live sandboxes: 17 failures across four suites.
      #     Overlapping it needs a second cluster, which needs its own role
      #     provisioning, inside a git hook.
      #   * Everything else concurrent (partitions plus both sibling apps)
      #     is 52s, but `ExSandbox.Egress.SupervisionTest` failed on
      #     `:econnrefused` under eight BEAMs and passes alone. A gate that
      #     flakes under its own load is worse than a slow one, because the
      #     response to it is `--no-verify`.
      #
      # Serialised behind `machine_global` the whole thing lands at ~120-150s
      # against 175s, for a new concurrency bug surface in the one place a
      # developer cannot debug it. CI gets the parallelism because a shard there
      # gets a whole runner and shares a cluster with nothing.
      #
      # ⚠️ RE-MEASURED 2026-09-02, and the conclusion above flipped -- not
      # because it was wrong, but because the tier it measured grew 14x. On
      # 2026-08-23 `:machine_global` was 83 tests in 67s against a 175s suite.
      # It is now 136 tests in ~927s against a 1063s suite, and TEN tests are
      # 705s of it: `Axonn.Design.Backend.{Operations,MigrationFailure,Seed,
      # Completion,Generation}DockerTest` each materialize a Phoenix app, boot a
      # container, migrate and compile it, at 64-77s per test. That is honest
      # end-to-end work and none of it is waste -- but it had quietly become 87%
      # of what a developer waits for on every push.
      #
      #   * `apps/axonn` less `:machine_global`: 2202 tests, 109.0s
      #   * the `:machine_global` tier alone:      117 tests, ~251s
      #
      # MEASURED 2026-09-03, after `pre-bake-the-sandbox-image` moved the cold
      # `deps.get` into an image layer: those same ten tests no longer pay
      # 64-77s each, and the tier fell from ~941s to ~251s. It is still more
      # than twice the rest of the app, so it stays excluded. Nothing is
      # dropped: `.github/workflows/ci.yml`
      # already runs `--only machine_global:true` as its own unpartitioned
      # shard, and this exclusion is that shard's exact complement. Run them
      # locally on purpose with `mix test --only machine_global:true` -- it
      # needs a working Docker daemon and takes minutes, not seconds.
      #
      # ⚠️ The VALUE form, matching the CI shard. A bare `--exclude
      # machine_global` matches on tag PRESENCE, so a test that ever opts out
      # with `machine_global: false` would be excluded here AND skipped by that
      # shard's `:true`, and would run nowhere at all.
      #
      # Still NOT partitioned, and still for this note's own reason. But the two
      # apps DO overlap now, which is the one piece of parallelism this note
      # used to refuse. The refusal was that the web suite held load-SENSITIVE
      # graders -- `StudioPreviewCanvasTest`'s SC-010 drives 36 concurrent
      # streams and asserts a frame budget -- so a second BEAM beside it bought
      # 45s and a flake. Those two describes carry `@describetag :soak` as of
      # `test_helper.exs`, excluded unless `AXONN_SOAK=1`, so they do not run in
      # the gate this note was protecting and the cost it priced is no longer
      # on the table. MEASURED 2026-09-17: 4036/4036 and 1682/1682 side by
      # side, about six minutes against eleven serial.
      #
      # Nothing else is shared. Each app gets its own Postgres container per
      # invocation (`axonn.test.container`; `apps/axonn_web` too as of
      # 2026-09-21, before which it connected to the compose server), so they
      # are not two clients of one cluster. They do share one `_build`, where Mix's
      # build lock is keyed on the path and therefore correct: the two compiles
      # serialise and the two runs then diverge. ⚠️ That lock is keyed on the
      # path STRING, so worktrees symlinking one `_build` never exclude each
      # other -- give a worktree its own, cloned with `cp -Rc`.
      #
      # Sobelow runs here and not on commit (operator, 2026-09-25): a
      # commit-time scan held every commit on one pre-existing finding. It
      # fails on medium confidence or above; a reviewed false positive is a
      # row in `apps/axonn/SOBELOW-SKIPS.md` and a fingerprint in
      # `.sobelow-skips`, which `--skip` honours.
      prepush: [
        "compile --warnings-as-errors",
        "deps.unlock --check-unused",
        "format --check-formatted",
        &check_frozen_corpus/1,
        "openspec.ash.sync --check",
        "cmd --app axonn mix sobelow --skip --exit medium",
        &test_side_by_side/1
      ],

      # T0: the deterministic floor the agent loop gates on every iteration.
      #
      # It is `prepush` minus `test`, and the difference is deliberate rather
      # than an oversight. The loop runs `verify` as gate 1 and `verify.change`
      # -- a test run SCOPED to the apps the diff touches -- as gate 3, because
      # a full suite on every iteration is the most expensive thing the loop
      # could do and most of it cannot be affected by the change in hand.
      #
      # Deliberately NOT here: credo. There is no `.credo.exs` in this repo, so
      # `mix credo` would run against defaults and emit noise the loop would
      # treat as signal. Adding credo is its own change, starting with a config.
      verify: [
        "compile --warnings-as-errors",
        "format --check-formatted",
        "deps.unlock --check-unused",
        &check_openspec_changes/1,
        "openspec.ash.sync --check",
        # Here AND in `precommit` since OPEN-020. `verify` is the loop's
        # per-iteration gate, which is exactly where a task transitions to done
        # -- that is why this step was written here. What it could not do from
        # here is run: nothing invokes `mix verify` outside the loop, and the
        # unrecorded count reached 1109 against a ceiling of 440 unobserved.
        # See the copy in `precommit` for the full reading.
        "mutants.check",
        # Cheap and adjacent: no mutation, no test run, just a refusal to carry a
        # target list naming something that is no longer there. It belongs beside
        # `mutants.check` because both answer "is the fault-injection mechanism
        # still pointed at anything", and a renamed module would otherwise shrink
        # the sweep's denominator in silence -- a survivor rate that improves
        # because a target vanished is the worst reading this gate could give.
        "mutants.sweep --check-targets"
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
          "git core.hooksPath -> .githooks (commit-msg checks the message, pre-push runs `mix prepush`)"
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
                env: [{"MIX_ENV", "test"}],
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

  # A directory under `openspec/changes/` is an active change, or it is a
  # defect: `openspec list` reads that listing, so a directory with no
  # `.openspec.yaml` behind it reports as work in flight that nobody proposed.
  # Every planning session after that one is reading a phantom.
  #
  # ⚠️ Here rather than only in the suite, and the reason is that a stray is
  # UNTRACKED. `AxonnWeb.OpenspecArchiveDisciplineTest` asserts the same thing
  # and says more about why, but it runs in `prepush` and in CI -- and CI works
  # from a fresh checkout, where a stray cannot exist by construction. The one
  # environment that can hold one is a developer's own tree, which is also the
  # only one this check runs in. MEASURED 2026-09-03: two of them
  # (`studio-visual-language`, `studio-chat-first-surface`) sat in a worktree
  # for days, misreporting as active, and surfaced only when someone ran the
  # whole web suite.
  #
  # Costs one `File.ls!` and one `File.exists?` per entry, so it belongs beside
  # `check_frozen_corpus/1` at commit time rather than in `prepush`: the
  # directory appears during a run, and by push time nothing in the diff
  # explains where it came from.
  # `spec/tenancy` fails `openspec validate` by design and is expected to keep
  # failing: the capability is derived-region-only, so it holds no prose
  # requirement, and the validator's `Spec must have at least one requirement`
  # assumes prose is where a capability is described. In this repo the
  # `ash-derived` region is, and Principle III forbids restating it. The
  # comment at the top of `openspec/specs/tenancy/spec.md` is the long form and
  # is the reason this line exists; clearing the ERROR by inventing a
  # placeholder requirement is the exact defect that file names.
  #
  # Like `@tolerated_contract_tests`, this is a RATCHET: it may only ever
  # shrink. NEVER add an entry to make a commit pass -- a change or spec that
  # stopped parsing is precisely what this gate is for.
  @tolerated_openspec_failures []

  defp check_openspec_validity(_args) do
    cond do
      not File.dir?("openspec") ->
        # Same tolerance `check_frozen_corpus/1` and `check_openspec_changes/1`
        # extend to a checkout with no planning tree.
        :ok

      System.find_executable("openspec") == nil ->
        # The CLI is an npm package, not a mix dependency, so a checkout that
        # has not installed it cannot be gated by it. Loud, because a gate that
        # silently stops running is worse than one that is absent.
        Mix.shell().info([
          :yellow,
          "note: `openspec` is not on PATH, so `openspec validate --all` did not run.\n",
          "      Install it (`pnpm add -g openspec`) to get this gate back.",
          :reset
        ])

      true ->
        run_openspec_validate()
    end
  end

  defp run_openspec_validate do
    {output, _status} =
      System.cmd("openspec", ["validate", "--all", "--no-interactive"], stderr_to_stdout: true)

    failed =
      output
      |> String.split("\n")
      |> Enum.flat_map(fn line ->
        case Regex.run(~r/^\s*\x{2717}\s+(\S+)$/u, String.trim_trailing(line)) do
          [_, id] -> [id]
          nil -> []
        end
      end)

    unexpected = failed -- @tolerated_openspec_failures
    fixed = @tolerated_openspec_failures -- failed

    cond do
      unexpected != [] -> Mix.raise(openspec_invalid_message(unexpected))
      fixed != [] -> Mix.raise(stale_openspec_tolerations_message(fixed))
      true -> :ok
    end
  end

  defp openspec_invalid_message(ids) do
    headline =
      case ids do
        [_] -> "1 item under openspec/ no longer validates:"
        many -> "#{length(many)} items under openspec/ no longer validate:"
      end

    """
    #{headline}

        #{Enum.join(ids, "\n    ")}

    Read the reason with the command the validator itself prints:

        openspec validate <name> --type change    # or --type spec

    The usual causes are a delta that names a requirement under a title the
    target spec does not hold, a `### Requirement: ` heading that lost its
    prefix (the parser recognises no other form, and an unparsed requirement is
    an unvalidated one), or a `#### Scenario:` heading with no body.

    Do NOT add the name to @tolerated_openspec_failures in mix.exs. That list is
    for `spec/tenancy`, which fails by design; anything else is this gate
    working.
    """
  end

  defp stale_openspec_tolerations_message(fixed) do
    """
    #{length(fixed)} entry/entries in @tolerated_openspec_failures (mix.exs) now
    validate cleanly:

        #{Enum.join(fixed, "\n    ")}

    Delete those lines. That is the ratchet tightening, which is the only
    direction it moves.
    """
  end

  defp check_openspec_changes(_args) do
    changes = "openspec/changes"

    strays =
      case File.ls(changes) do
        # Not every checkout has a planning tree, and one that does not is not
        # a failing gate -- the same tolerance `check_frozen_corpus/1` extends
        # to a source tarball.
        {:error, _} ->
          []

        {:ok, entries} ->
          entries
          |> Enum.reject(&(&1 == "archive"))
          |> Enum.filter(&stray?(changes, &1))
          |> Enum.sort()
      end

    if strays != [], do: Mix.raise(strays_message(changes, strays))
  end

  # A contract test that a change's implementing agent could edit is a grader
  # the graded party owns. `openspec.ash.verify`'s `scenario_file/2` already
  # confines a scenario's `test:` path to
  # `openspec/changes/<change>/contract/` for exactly that reason -- but it
  # only says so at grading time, by refusing to grade (exit 3), long after
  # the agent that misfiled the test has finished and gone.
  #
  # MEASURED 2026-09-04: three separate lanes independently wrote their
  # contract tests to `apps/axonn/test/contract/`, and each was caught only by
  # a human reading that lane's output. The oracle is the wrong place to learn
  # this, because by then the diff that explains it is someone else's. Here it
  # fails in the commit that writes the file, in the lane that wrote it.
  #
  # This checks LOCATION only. Whether a scenario's test exists, carries its
  # `@moduletag scenario:` and passes stays the oracle's question -- that needs
  # a compiled tree and a test run, which is not what a per-commit gate is.
  # ⚠️ This list is a RATCHET: it may only ever shrink. It started at eight --
  # the files that already existed when this check was written -- because the
  # alternative was a gate that is red for everyone on the day it lands, over
  # files belonging to changes that are still in flight, and a gate whose first
  # act is to block unrelated work is one people learn to pass with
  # `--no-verify`.
  #
  # Seven of those eight belonged to `move-what-is-not-the-cli-out-of-the-cli`
  # and were moved into its `contract/` directory on 2026-09-15, which is what
  # this message has told every reader to do since it was written. What the move
  # bought is not tidiness: all seven scenarios had been `ungradeable` for as
  # long as they sat here, because `openspec.ash.verify` resolves a scenario's
  # `test:` only against the change directory, so the change had never been
  # graded once. The eighth belongs to the change that wrote
  # `design_with_no_tokens_is_noted_not_refused_test.exs` and is that change's
  # to move, under the standing rule that a failure outside a change's scope is
  # reported rather than fixed by whoever finds it.
  #
  # Deleting a line here is the only permitted edit. NEVER add one to make a
  # commit pass: a new entry is the exact regression this check exists to
  # catch, and the file it names has handed an agent its own grader back.
  @tolerated_contract_tests [
    "apps/axonn/test/contract/design_with_no_tokens_is_noted_not_refused_test.exs"
  ]

  defp check_contract_test_location(_args) do
    present =
      "apps/*/test/contract/**/*_test.exs"
      |> Path.wildcard()
      |> Enum.sort()

    misfiled = present -- @tolerated_contract_tests

    # The ratchet's other half, and the reason it cannot quietly stop biting: a
    # tolerated entry that no longer names a file has been fixed, and leaving
    # it listed would silently re-tolerate a file of that name reappearing.
    stale = @tolerated_contract_tests -- present

    cond do
      misfiled != [] -> Mix.raise(misfiled_contract_tests_message(misfiled))
      stale != [] -> Mix.raise(stale_tolerations_message(stale))
      true -> :ok
    end
  end

  defp stale_tolerations_message(stale) do
    """
    #{length(stale)} entry/entries in @tolerated_contract_tests (mix.exs) name a file
    that is no longer there, so the ratchet is holding a slot open for nothing:

        #{Enum.join(stale, "\n    ")}

    Delete those lines. That is the ratchet tightening, which is the only
    direction it moves.
    """
  end

  defp misfiled_contract_tests_message(misfiled) do
    headline =
      case misfiled do
        [_] -> "1 contract test sits where the change it grades could edit it:"
        many -> "#{length(many)} contract tests sit where the changes they grade could edit them:"
      end

    """
    #{headline}

        #{Enum.join(misfiled, "\n    ")}

    Move each one to `openspec/changes/<change-id>/contract/`, which is the
    only path `openspec.ash.verify` will resolve a scenario's `test:` against,
    and which is read-only to that change's implementing agent:

        git mv apps/<app>/test/contract/<file> openspec/changes/<change>/contract/<file>

    Then rename the module `Axonn.Contract.X` -> `Contract.X` and give it the
    `@moduletag scenario: "<full scenario id>"` line the oracle selects on --
    a scenario with no verdict is `ungradeable`, which takes the whole change
    to exit 3 rather than to a failure you can read.

    If a test under `test/contract/` is NOT a scenario's grader, it is in the
    wrong directory for a second reason: name it for what it checks and move
    it beside the code it covers.
    """
  end

  defp stray?(changes, entry) do
    dir = Path.join(changes, entry)
    File.dir?(dir) and not File.exists?(Path.join(dir, ".openspec.yaml"))
  end

  defp strays_message(changes, strays) do
    headline =
      case strays do
        [_] ->
          "1 directory under #{changes}/ holds no .openspec.yaml, so `openspec list`\nreports it as an active change with nothing behind it:"

        many ->
          "#{length(many)} directories under #{changes}/ hold no .openspec.yaml, so `openspec list`\nreports them as active changes with nothing behind them:"
      end

    """
    #{headline}

        #{Enum.map_join(strays, "\n    ", &describe_stray(changes, &1))}

    A directory holding nothing but screenshots is a test artifact: a browser
    test wrote a picture into a change by a constant path after that change was
    archived, and `File.mkdir_p!/1` recreated it. Delete it, and resolve the
    destination with `AxonnWeb.TestSupport.ChangeArtifacts.change_dir/1` in
    whichever test wrote it.

    A directory holding anything else is a change someone started and did not
    finish. Look before deleting it -- `openspec new change` writes the
    `.openspec.yaml` that would make it real.
    """
  end

  defp describe_stray(changes, stray) do
    contents = changes |> Path.join(stray) |> File.ls!() |> Enum.sort()

    case contents do
      ["screenshots"] -> "#{stray}/ (screenshots only -- rm -rf #{changes}/#{stray})"
      [] -> "#{stray}/ (empty -- rmdir #{changes}/#{stray})"
      _ -> "#{stray}/ (holds #{Enum.join(contents, ", ")})"
    end
  end

  defp usage_rules do
    # Example for those using claude.
    [
      file: "CLAUDE.md",
      # rules to include directly in CLAUDE.md
      usage_rules: [
        # `:ash` and `:phoenix` are deliberately NOT listed. As `link: :at`
        # entries they put 63,702 bytes -- about 15.9k tokens -- into every
        # session, and MEASURED 2026-09-01 the `references/` trees of the two
        # skills below hold the same files byte-for-byte apart from a 6-line
        # SPDX header, so the whole stack was paid for on every session and
        # read on the few that touched a resource or a LiveView.
        #
        # The skills carry them on demand instead. Three things keep them
        # reachable, and none is a hope: each skill's description says to
        # consult it for domain and web-layer work, `docs/agents/conventions.md`
        # requires consulting usage rules before using a dependency's API, and
        # `CLAUDE.md`'s Project guidelines name the two skills by name below
        # the sync marker.
        #
        # 017 T007. Identity and the membership audit trail.
        #
        # `ash_authentication` and `ash_events` went the same way first, for
        # the same reason and 35,778 bytes of it, though both are live
        # (`ash_events` in three Accounts resources). Paid twice, read once.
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
