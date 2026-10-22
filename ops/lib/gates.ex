defmodule Ops.Gates do
  @moduledoc """
  The steps of `precommit`, `prepush` and `openspec.check` as data, the runner
  that reports every failure in one run, the generated gate table and the
  mechanical fixes (`verification/FR-044`, `FR-045`, `FR-046`).

  A fix is `{:run, command}`, a command with no judgment that `mix fix` runs;
  `{:command, command}`, one a person decides to run; or `{:edit, text}`, where
  to edit and what to put there.
  """

  @behaviour Gatehouse.Gate

  defmodule Step do
    @moduledoc """
    One gate step: what it checks, how to run it, its prerequisites, the steps
    it starts after (`nil`: the step listed before it), its diff scope and its
    fix.
    """
    @enforce_keys [:name, :run, :fix]
    defstruct [:name, :run, :fix, :command, checks: "", needs: [], after: nil, scope: nil]

    @type fix :: {:run, String.t()} | {:command, String.t()} | {:edit, String.t()} | nil
    @type t :: %__MODULE__{
            name: String.t(),
            run: ([String.t()] -> term()),
            fix: fix(),
            command: String.t() | nil,
            checks: String.t(),
            needs: [String.t()],
            after: [String.t()] | nil,
            scope: String.t() | nil
          }
  end

  defmodule Result do
    @moduledoc "One step's outcome: `:ok`, `:failed`, `:unaffected` (the diff cannot affect it) or `:blocked` (a prerequisite failed)."
    defstruct [:step, :status, seconds: 0.0, message: nil, blocked_by: []]

    @type t :: %__MODULE__{
            step: Ops.Gates.Step.t(),
            status: :ok | :earlier | :failed | :unaffected | :blocked,
            seconds: float(),
            message: String.t() | nil,
            blocked_by: [String.t()]
          }
  end

  @root Path.expand("../..", __DIR__)
  @doc_path "docs/agents/gates.md"
  @start "<!-- gates:start -->"
  @stop "<!-- gates:end -->"
  @compile_step "compile"

  @doc "The repository root."
  def root, do: @root

  @impl true
  def steps(gate), do: gate |> list() |> Enum.map(&struct(Gatehouse.Step, Map.from_struct(&1)))

  @impl true
  def tables do
    [
      {:precommit, :steps, "`mix precommit`"},
      {:prepush, :steps, "`mix prepush`"},
      {:openspec_check, :checks, "`mix openspec.check`"}
    ]
  end

  @impl true
  def wrap(:prepush, run) do
    System.put_env("AXONN_PREPUSH", "1")
    run.()
  end

  def wrap(_gate, run), do: run.()

  @impl true
  def fixes(argv) do
    repoint()
    lower_hygiene()
    write_tier_table()
    if "--golden" in argv, do: golden()
  end

  @doc "The steps of a gate list, in run order."
  @spec list(:precommit | :prepush | :openspec_check) :: [Step.t()]
  def list(:precommit) do
    checks()
    |> Enum.reject(&(&1.name in ["packages compile alone", "layers"]))
  end

  def list(:prepush) do
    [compile | rest] = Enum.map(checks(), &%{&1 | scope: nil})

    static =
      [compile | rest] ++
        [
          step("openspec.check", "every OpenSpec and docs process check",
            run: task("openspec.check"),
            needs: [@compile_step],
            fix: {:edit, "what the Fix: line under each failing check above names"}
          ),
          step("sandbox.prewarm_audit", "the generated apps' template lock against OSV",
            run: task("sandbox.prewarm_audit"),
            needs: [@compile_step],
            fix: {:edit, "the advisory above: bump the template lock in range"}
          ),
          step("sobelow", "security findings at medium confidence or above",
            command: "cmd --app axonn mix sobelow --skip --exit medium",
            run: task("cmd", ~w(--app axonn mix sobelow --skip --exit medium)),
            fix:
              {:edit,
               "the finding above; a reviewed false positive gets a row in apps/axonn/SOBELOW-SKIPS.md and its fingerprint in apps/axonn/.sobelow-skips"}
          )
        ]

    checked = Enum.map(static, & &1.name)

    repeat_fix =
      {:edit, "the test above: rerun it with the seed shown and remove the order it depends on"}

    lane_fix = {:edit, "the failing test in the lane log above"}

    tests =
      for step <- [
            step("test_system", "the gate tooling's own tests",
              run: fn _argv -> test_system() end,
              fix: {:edit, "the failing test above"}
            ),
            step(
              "package_repeat",
              "a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`)",
              run: fn _argv -> package_repeat(3) end,
              fix: repeat_fix
            ),
            step(
              "product_repeat",
              "the product tests this push selects give the same outcome under 3 seeds (`testing/FR-015`)",
              run: fn _argv -> product_repeat(3) end,
              fix: repeat_fix
            ),
            step(
              "affected_platform",
              "other unpassed tests, graders and due tiers (`testing/FR-003`)",
              command: "test.affected",
              run: affected("platform"),
              fix: lane_fix
            ),
            step(
              "affected_product",
              "unpassed product tests (`testing/FR-003`)",
              command: "test.affected --part product",
              run: affected("product"),
              after: ["product_repeat"],
              fix: lane_fix
            )
          ],
          do: %{step | needs: checked, after: step.after || []}

    static ++
      tests ++
      [
        step("test.quarantine", "the quarantined tests (report)",
          run: task("test.quarantine"),
          needs: checked,
          after: Enum.map(tests, & &1.name),
          fix: lane_fix
        )
      ]
  end

  def list(:openspec_check) do
    [
      spec_check("change shape", Gatehouse.OpenSpec.ChangeShape,
        fix:
          {:edit,
           "each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/"}
      ),
      axonn_check("consumers", [Axonn, OpenspecCheck, Consumers],
        fix:
          {:edit,
           "each draft printed above: a `level:` in .openspec.yaml, and at `level: platform` a `## Consumers` section in proposal.md (two consumers, the first a path that exists, `Cost:` and `Escape hatch:`), or `one (incubating)`"}
      ),
      spec_check("openspec validate", Gatehouse.OpenSpec.Validity,
        fix: {:edit, "the change file and line `openspec validate --all` printed above"}
      ),
      spec_check("openspec.ids.check", Gatehouse.OpenSpec.Ids,
        fix:
          {:edit,
           "the colliding id printed above in the open change; `mix openspec.id.next` gives a free one"}
      ),
      spec_check("openspec.status.check", Gatehouse.OpenSpec.Status,
        fix:
          {:edit, "each change printed above: its status in tasks.md must match its ticked tasks"}
      ),
      axonn_check("openspec.evidence --check", [Mix, Tasks, Openspec, Evidence],
        fix:
          {:edit,
           "each tasks.md line printed above: a Fault-injection and Caught-by pair, a mutate record, or `{no-behavior: reason}`"}
      ),
      axonn_check("mutants.check", [Mix, Tasks, Mutants, Check],
        fix:
          {:edit,
           "each record printed above: rerun its `mix mutate --record` or kill the surviving mutant"}
      ),
      spec_check("contract test location", Gatehouse.OpenSpec.ContractTestLocation,
        fix: {:edit, "each contract test printed above: move it to the path it names"}
      ),
      axonn_check("change files", [Axonn, OpenspecCheck, ChangeFiles],
        fix:
          {:edit, "each file printed above: delete it, or move it under contract/ or evidence/"}
      ),
      spec_check("pending graders", Gatehouse.OpenSpec.PendingGraders,
        fix:
          {:edit,
           "each grader printed above: name an unticked task of its change in `pending:`, or drop the tag"}
      ),
      spec_check("scenario links", Gatehouse.OpenSpec.ScenarioLinks,
        fix:
          {:edit,
           "each finding printed above: key a test by the scenario id, or fix the key's module or function; an unlinked scenario may take a row in ops/baselines/unlinked_scenarios.baseline"}
      ),
      %Step{
        name: "docs.refs",
        run: task("docs.refs"),
        fix: {:edit, "each doc line printed above: point the reference at code that exists"}
      },
      %Step{
        name: "docs.links",
        run: task("docs.links"),
        fix:
          {:edit, "each doc line printed above: point the link at a file and anchor that exist"}
      },
      spec_check("archived scenarios promoted", Gatehouse.OpenSpec.ArchivedScenarios,
        fix:
          {:edit,
           "each archived test printed above: `mix fix` for a rename, else a `# promoted-to:` line"}
      ),
      axonn_check("tier table", [Axonn, OpenspecCheck, TierTable],
        fix: {:run, "mix openspec.check --write-tier-table"}
      ),
      axonn_check("debugging doc", [Axonn, OpenspecCheck, DebuggingDoc],
        fix: {:edit, "docs/agents/debugging.md where it no longer matches the code printed above"}
      ),
      %Step{
        name: "gates.check",
        run: task("gates.check"),
        fix: {:run, "mix gates.check --write"}
      },
      %Step{
        name: "docs.rules",
        run: task("docs.rules"),
        fix:
          {:edit,
           "each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)`"}
      },
      axonn_check("bookkeeping.attributes", [Axonn, OpenspecCheck, BookkeepingAttributes],
        fix:
          {:edit,
           "`.gitattributes`: give each file printed above the `merge=bookkeeping` attribute"}
      )
    ]
  end

  defp spec_check(name, check, fix: fix) do
    %Step{
      name: name,
      fix: fix,
      run: fn _argv ->
        case Gatehouse.Gates.run_check(check, Gatehouse.Config.root()) do
          {:ok, ""} -> :ok
          {:ok, text} -> Mix.shell().info([:yellow, "#{name}: reported\n", text])
          {:failed, text} -> {:error, text}
        end
      end
    }
  end

  defp axonn_check(name, parts, fix: fix) do
    module = Module.concat(parts)
    %Step{name: name, fix: fix, run: fn _argv -> module.check(Gatehouse.OpenSpec.Tree.load()) end}
  end

  defp checks do
    [
      step(@compile_step, "compiles with warnings as errors",
        command: "compile --warnings-as-errors",
        run: task("compile", ["--warnings-as-errors"]),
        fix: {:edit, "the file and line the compiler above"}
      ),
      step(
        "packages compile alone",
        "each kernel package compiles outside the umbrella (`agents/FR-440`, `platform/FR-004`)",
        run: fn _argv -> packages_compile_alone() end,
        fix: {:edit, "the package file and line the compiler above"}
      ),
      step("deps.unlock", "no unused entry in mix.lock",
        command: "deps.unlock --check-unused",
        run: task("deps.unlock", ["--check-unused"]),
        fix: {:run, "mix deps.unlock --unused"}
      ),
      step("format", "the formatter would change nothing",
        command: "format --check-formatted",
        scope: "format",
        run: fn argv -> Mix.Task.run("format", ["--check-formatted" | argv]) end,
        fix: {:run, "mix format"}
      ),
      step("frozen corpus", "nothing under docs/legacy/ changed",
        command: "ops/scripts/check-frozen-corpus.sh",
        run: fn _argv -> frozen_corpus() end,
        fix: {:command, "git restore --source=HEAD --staged --worktree docs/legacy"}
      ),
      step("assets.stale", "built bundles are newer than their sources",
        command: "axonn_web.assets.stale",
        scope: "assets.stale",
        run: task("axonn_web.assets.stale"),
        needs: [@compile_step],
        fix:
          {:run, "cd apps/axonn_web && mix assets.build && cd ../axonn_admin && mix assets.build"}
      ),
      step("vendor_tailwind", "the vendored Tailwind build matches `config :tailwind`",
        command: "design.vendor_tailwind --check",
        scope: "vendor_tailwind",
        run: task("design.vendor_tailwind", ["--check"]),
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn && mix design.vendor_tailwind"}
      ),
      step("design.lint", "design-system rules; the studio and kit ceilings are reported",
        scope: "design.lint",
        run: task("design.lint"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above; a ceiling overflow is reported and needs no edit"}
      ),
      step("lint.comments", "comments state what is true now, never history",
        scope: "lint.comments",
        run: task("lint.comments"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each file:line above: delete the comment or say what is true now; history goes in the OpenSpec change"}
      ),
      step("lint.template_comments", "base-template comments speak about the application",
        scope: "lint.template_comments",
        run: task("lint.template_comments"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each file:line above: rewrite as a one-line rule for the application, or delete it"}
      ),
      step("gettext", "the gettext catalogue holds every msgid (`studio/FR-189`)",
        command: "gettext.extract --check-up-to-date",
        scope: "gettext",
        run: fn _argv -> gettext_extracted() end,
        needs: [@compile_step],
        fix: {:run, "cd apps/axonn_web && mix gettext.extract --merge"}
      ),
      step("canvas_editor", "the editor engine's own node tests",
        command: "node --test",
        scope: "canvas_editor",
        run: fn _argv -> canvas_editor_tests() end,
        fix: {:edit, "the failing test above, under packages/canvas-editor/"}
      ),
      step(
        "source_rules",
        "the rules about source text (`testing/FR-026`)",
        scope: "source_rules",
        run: fn _argv -> source_rules() end,
        needs: [@compile_step],
        fix: {:edit, "each file:line above, or permit it in its rule"}
      ),
      step(
        "package_tests",
        "a framework package's tests stay standalone, keyed and unhurried; its test.ceiling overflow is reported (`testing/FR-006` to `FR-010`)",
        scope: "package_tests",
        run: fn argv -> package_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "product_tests",
        "framework form, keyed, sync reason; a test.ceiling overflow is reported (`testing/FR-011`..`FR-015`)",
        scope: "product_tests",
        run: fn argv -> product_tests(argv) end,
        fix: {:edit, "each file:line above; a reported ceiling overflow needs no edit"}
      ),
      step(
        "quarantine",
        "quarantine tags are owned and dated; the cap is reported (`testing/FR-050`)",
        run: fn _argv -> quarantine() end,
        fix: {:edit, "fix the test above, drop its tag"}
      ),
      step(
        "gate_answers",
        "test gate answers are declared, via the kit (`testing/FR-034`)",
        scope: "gate_answers",
        run: fn argv -> gate_answers(argv) end,
        fix: {:edit, "each file:line above: a declared action, `refuses: true` or answer/3"}
      ),
      step(
        "test_put_env",
        "a test declares its config and OS env, never `Application.put_env` or `System.put_env` (`testing/FR-039`, `testing/FR-049`)",
        scope: "test_put_env",
        run: fn argv -> test_put_env(argv) end,
        fix:
          {:edit,
           "each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1"}
      ),
      step(
        "journey_acts",
        "a smoke journey holds an act that needs a browser, and each client hook is named by one (`verification/FR-062`)",
        scope: "journey_acts",
        run: fn argv -> journey_acts(argv) end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the journey above: `needs: :browser` on the act that does, or `hooks: [...]` naming the hook"}
      ),
      step(
        "lint.examples",
        "a changed action has a companion or an untested reason (`verification/FR-009`)",
        scope: "lint.examples",
        run: task("lint.examples"),
        needs: [@compile_step],
        fix:
          {:edit,
           "the action above: add its `*_examples_test.exs` companion or an `untested` reason"}
      ),
      step(
        "lint.tautology",
        "no ensures or expect runs the action it checks (`verification/FR-006`)",
        scope: "lint.tautology",
        run: task("lint.tautology"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: compute the expected value without the action"}
      ),
      step(
        "domain_graph",
        "no forbidden context edge; an edge past its baseline is reported (`verification/FR-043`)",
        command: "run --no-start ops/scripts/domain_graph.exs --check",
        scope: "domain_graph",
        run: fn _argv ->
          Mix.Task.rerun("run", ["--no-start", "ops/scripts/domain_graph.exs", "--check"])
        end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the forbidden edge above: call the export; a reported edge is recorded with `--write-baseline --allow-raise`"}
      ),
      step(
        "reference_layers",
        "no relationship points to a higher layer (`platform/FR-032`)",
        command: "run --no-start ops/scripts/reference_layers.exs --check",
        scope: "reference_layers",
        run: fn _argv ->
          Mix.Task.rerun("run", ["--no-start", "ops/scripts/reference_layers.exs", "--check"])
        end,
        needs: [@compile_step],
        fix: {:edit, "the relationship above: invert it, or hold the id as data"}
      ),
      step(
        "context_exports",
        "names only exports; a list off its ceiling is reported (`platform/FR-003`)",
        command: "run --no-start ops/scripts/context_exports.exs",
        scope: "context_exports",
        run: fn _argv ->
          Mix.Task.rerun("run", ["--no-start", "ops/scripts/context_exports.exs"])
        end,
        needs: [@compile_step],
        fix: {:edit, "the reference above: name an export, or list it in ops/contexts.exs"}
      ),
      step(
        "layers",
        "no wrong-way layer reference once blocking (`platform/FR-025`)",
        command: "run --no-start ops/scripts/layers.exs check",
        run: fn _argv ->
          Mix.Task.rerun("run", ["--no-start", "ops/scripts/layers.exs", "check"])
        end,
        needs: [@compile_step],
        fix: {:edit, "the reference above: name a lower layer's public module"}
      ),
      step(
        "boundary_opt_outs",
        "boundary opt-outs past an app's row are reported (`verification/FR-057`)",
        command: "run --no-start ops/scripts/boundary_opt_outs.exs",
        scope: "boundary_opt_outs",
        run: fn _argv ->
          Mix.Task.rerun("run", ["--no-start", "ops/scripts/boundary_opt_outs.exs"])
        end,
        needs: [@compile_step],
        fix: {:edit, "the module above: declare its Boundary `deps:` and `exports:` instead"}
      ),
      step(
        "package_surface",
        "a package's unused exports and options, logic as data, stray env reads and test kit calls off its surface are reported (`platform/FR-040`..`FR-042`, `testing/FR-055`)",
        command: "package_surface",
        scope: "package_surface",
        run: fn _argv -> package_surface() end,
        fix: {:edit, "the export, option or read above: use, hide or delete it"}
      ),
      step(
        "effects.check",
        "external calls and after-commit enqueues from a resource change past the allowance are reported (`platform/FR-023`)",
        run: task("effects.check"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each file:line above: declare it in the resource's `effects`; drop stale baseline lines"}
      ),
      step(
        "axonn.observability.check",
        "every metric name reads back to a declaration; ports go through their door (`observability/FR-002`)",
        run: task("axonn.observability.check"),
        needs: [@compile_step],
        fix:
          {:edit,
           "each name or file:line above: name a declared target, or call the port through `Binding.call/3`"}
      ),
      step(
        "lint.max_runs",
        "a bare `max_runs:` literal past its ceiling is reported (`verification/FR-019`)",
        scope: "lint.max_runs",
        run: task("lint.max_runs"),
        needs: [@compile_step],
        fix: {:edit, "each file:line above: drop the literal or state its reason in a comment"}
      ),
      step(
        "usage_rules",
        "the generated skills match the usage rules they come from (`verification/FR-055`)",
        command: "usage_rules.sync --check",
        scope: "usage_rules",
        run: fn _argv -> usage_rules_synced() end,
        needs: [@compile_step],
        fix: {:run, "mix usage_rules.sync --yes"}
      ),
      step(
        "ash_codegen",
        "each touched project's snapshots and migrations match its resources (`platform/FR-047`)",
        command: "ash.codegen --check, per project",
        scope: "ash_codegen",
        run: fn argv -> ash_codegen(argv) end,
        needs: [@compile_step],
        fix:
          {:edit,
           "the resource above, or generate its migration with `mix ash.codegen <name>` and the project's `--domains`, `--snapshot-path` and `--migration-path`"}
      ),
      step("openspec.ash.sync", "derived spec zones match the resources",
        command: "openspec.ash.sync --check",
        run: task("openspec.ash.sync", ["--check"]),
        needs: [@compile_step],
        fix: {:run, "mix openspec.ash.sync"}
      )
    ]
  end

  defp step(name, checks, opts), do: struct!(Step, [name: name, checks: checks] ++ opts)

  defp task(name, args \\ []), do: fn argv -> Mix.Task.run(name, args ++ argv) end

  defp affected(part),
    do: fn argv -> Mix.Task.rerun("test.affected", ["--gate", "--part", part | argv]) end

  # -- running ---------------------------------------------------------------

  @doc """
  Runs `steps` and returns a result per step, in list order. A step starts
  once every step it `needs` or starts `after` has finished, and runs unless
  a step it `needs` did not pass; steps ready together run side by side, each
  output line prefixed with the step's name (`testing/FR-072`). `opts`:
  `changed:` the changed paths (a scoped step whose scope they cannot affect
  is `:unaffected`), `:diff` to read them against `HEAD` when each scoped step
  starts, or `nil` to run every step whole; `planner:` `(scope, paths -> :skip
  | {:run, argv})`; `passed:` the step names reported `:earlier` without
  running; `on_result:` called with each result as it lands.
  """
  @spec run([Step.t()], keyword()) :: [Result.t()]
  def run(steps, opts \\ []) do
    ctx = %{
      changed: Keyword.get(opts, :changed),
      planner: Keyword.get(opts, :planner, &diff_plan/2),
      passed: Keyword.get(opts, :passed, []),
      on_result: Keyword.get(opts, :on_result, fn _ -> :ok end),
      waits: waits(steps)
    }

    done = schedule(steps, %{}, %{}, ctx)
    Enum.map(steps, &Map.fetch!(done, &1.name))
  end

  defp waits(steps) do
    names = MapSet.new(steps, & &1.name)

    steps
    |> Enum.map_reduce(nil, fn step, previous ->
      waits = step.needs ++ (step.after || List.wrap(previous))
      {{step.name, Enum.filter(waits, &MapSet.member?(names, &1))}, step.name}
    end)
    |> elem(0)
    |> Map.new()
  end

  defp schedule(pending, running, done, ctx) do
    ready =
      Enum.filter(pending, fn step -> Enum.all?(ctx.waits[step.name], &is_map_key(done, &1)) end)

    settled = for step <- ready, result = settle(step, done, ctx), do: result

    cond do
      settled != [] ->
        done = Enum.reduce(settled, done, &finish(&1, &2, ctx))
        schedule(pending -- Enum.map(settled, & &1.step), running, done, ctx)

      match?([_], ready) and running == %{} ->
        [step] = ready
        done = finish(plan_step(step, ctx.changed, ctx.planner), done, ctx)
        schedule(pending -- ready, running, done, ctx)

      ready != [] ->
        running = Map.merge(running, Map.new(ready, &{start(&1, ctx).ref, &1}))
        schedule(pending -- ready, running, done, ctx)

      running != %{} ->
        receive do
          {ref, %Result{} = result} when is_map_key(running, ref) ->
            Process.demonitor(ref, [:flush])
            schedule(pending, Map.delete(running, ref), finish(result, done, ctx), ctx)
        end

      pending == [] ->
        done

      true ->
        raise ArgumentError,
              "steps that wait on each other: #{Enum.map_join(pending, ", ", & &1.name)}"
    end
  end

  defp settle(step, done, ctx) do
    blockers = Enum.filter(step.needs, &(done[&1] && done[&1].status in [:failed, :blocked]))

    cond do
      step.name in ctx.passed -> %Result{step: step, status: :earlier}
      blockers != [] -> %Result{step: step, status: :blocked, blocked_by: blockers}
      true -> nil
    end
  end

  defp finish(result, done, ctx) do
    ctx.on_result.(result)
    Map.put(done, result.step.name, result)
  end

  defp start(step, ctx) do
    Task.async(fn ->
      lines = prefixed(Process.group_leader(), "[#{step.name}] ")
      Process.group_leader(self(), lines)

      try do
        plan_step(step, ctx.changed, ctx.planner)
      after
        send(lines, {:flush, self()})

        receive do
          :flushed -> :ok
        end
      end
    end)
  end

  defp prefixed(target, prefix), do: spawn_link(fn -> prefix_lines(target, prefix, "") end)

  defp prefix_lines(target, prefix, partial) do
    receive do
      {:io_request, from, reply_as, {:put_chars, encoding, chars}} ->
        send(from, {:io_reply, reply_as, :ok})
        prefix_lines(target, prefix, put_lines(target, prefix, partial, chars, encoding))

      {:io_request, from, reply_as, {:put_chars, encoding, m, f, a}} ->
        send(from, {:io_reply, reply_as, :ok})
        prefix_lines(target, prefix, put_lines(target, prefix, partial, apply(m, f, a), encoding))

      {:io_request, _from, _reply_as, _request} = request ->
        send(target, request)
        prefix_lines(target, prefix, partial)

      {:flush, from} ->
        if partial != "", do: IO.write(target, [prefix, partial, "\n"])
        send(from, :flushed)
    end
  end

  defp put_lines(target, prefix, partial, chars, encoding) do
    text =
      case :unicode.characters_to_binary(chars, encoding) do
        text when is_binary(text) -> text
        _ -> IO.iodata_to_binary(chars)
      end

    {lines, [rest]} = (partial <> text) |> String.split("\n") |> Enum.split(-1)
    if lines != [], do: IO.write(target, Enum.map(lines, &[prefix, &1, "\n"]))
    rest
  end

  defp plan_step(%Step{scope: scope} = step, :diff, planner) when is_binary(scope),
    do: plan_step(step, changed(), planner)

  defp plan_step(%Step{scope: scope} = step, changed, planner)
       when is_binary(scope) and is_list(changed) do
    case planner.(scope, changed) do
      :skip -> %Result{step: step, status: :unaffected}
      {:run, argv} -> timed(step, argv)
    end
  end

  defp plan_step(step, _changed, _planner), do: timed(step, [])

  defp timed(step, argv) do
    Mix.shell().info([:cyan, "==> #{step.name}", :reset])
    started = System.monotonic_time(:millisecond)

    {status, message} =
      try do
        case step.run.(argv) do
          {:error, message} -> {:failed, message}
          _ -> {:ok, nil}
        end
      rescue
        error -> {:failed, Exception.message(error)}
      catch
        :exit, reason -> {:failed, "exited: #{inspect(reason)}"}
      end

    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    if message, do: Mix.shell().error(message)
    %Result{step: step, status: status, seconds: seconds, message: message}
  end

  defp diff_plan(scope, paths), do: Ops.DiffScope.plan(scope, paths)

  @doc "The changed paths against `HEAD`, or `nil` when the diff cannot be read."
  def changed do
    case Gatehouse.ChangedFiles.list("HEAD") do
      {:ok, paths} -> paths
      {:error, _} -> nil
    end
  end

  @doc "The results as a table: step, result, seconds and, for a step that did not pass, its fix."
  @spec summary([Result.t()]) :: String.t()
  def summary(results) do
    width = results |> Enum.map(&String.length(&1.step.name)) |> Enum.max(fn -> 4 end)

    rows =
      Enum.map_join(results, "\n", fn result ->
        name = String.pad_trailing(result.step.name, width)
        status = String.pad_trailing(status_text(result), 26)

        seconds =
          :erlang.float_to_binary(result.seconds / 1, decimals: 1) |> String.pad_leading(6)

        fix = if result.status == :failed, do: "  " <> fix_text(result.step.fix), else: ""
        String.trim_trailing("  #{name}  #{status}#{seconds}#{fix}")
      end)

    "#{rows}\n"
  end

  defp status_text(%Result{status: :blocked, blocked_by: by}),
    do: "skipped, #{Enum.join(by, ", ")} failed"

  defp status_text(%Result{status: :unaffected}), do: "unaffected by the diff"
  defp status_text(%Result{status: :failed}), do: "FAILED"
  defp status_text(%Result{status: :ok}), do: "ok"
  defp status_text(%Result{status: :earlier}), do: "passed earlier"

  @doc "A fix as text."
  def fix_text({:run, command}), do: "run `#{command}`"
  def fix_text({:command, command}), do: "run `#{command}`"
  def fix_text({:edit, text}), do: "edit #{text}"
  def fix_text(nil), do: "no fix declared"

  @doc """
  Runs a gate list, prints the table and raises naming every failed and
  skipped step when any did not pass.
  """
  def main([gate]) when gate in ["precommit", "prepush"] do
    name = String.to_atom(gate)
    if name == :prepush, do: System.put_env("AXONN_PREPUSH", "1")
    changed = if name == :precommit, do: :diff, else: nil
    results = run_gate(name, [changed: changed] ++ ledger_opts(name))
    if Enum.all?(results, &(&1.status in [:ok, :earlier, :unaffected])), do: File.rm(ledger())
    report(gate, results)
  end

  def main(argv), do: Mix.raise("usage: mix gates.run precommit|prepush, got #{inspect(argv)}")

  defp run_gate(:prepush, opts) do
    store = Gatehouse.Tests.Store.default(@root)
    started = System.os_time(:second)
    graph = Gatehouse.Tests.Affected.snapshot(@root, store)
    results = run(list(:prepush), opts)

    case Gatehouse.Tests.Affected.moved(graph, store, started) do
      [] ->
        :ok

      moved ->
        Mix.shell().info([
          :yellow,
          "changed during prepush, passes not kept:\n  " <> Enum.join(moved, "\n  ")
        ])
    end

    results
  end

  defp run_gate(name, opts), do: run(list(name), opts)

  @doc "The prepush steps passed since its last fully green run, which a rerun skips."
  def ledger, do: Path.join(@root, "_build/prepush.passed")

  defp ledger_opts(:precommit), do: []

  defp ledger_opts(:prepush) do
    passed =
      case File.read(ledger()) do
        {:ok, text} ->
          text |> String.split("\n", trim: true) |> Enum.uniq() |> List.delete("compile")

        _ ->
          []
      end

    if passed != [],
      do: Mix.shell().info("prepush: #{length(passed)} steps passed earlier, skipped")

    [
      passed: passed,
      on_result: fn
        %Result{status: :ok, step: step} -> File.write!(ledger(), step.name <> "\n", [:append])
        _ -> :ok
      end
    ]
  end

  @doc "Prints the summary of `results`; raises when a step failed or was skipped."
  def report(gate, results) do
    bad = Enum.filter(results, &(&1.status in [:failed, :blocked]))

    for %Result{status: :failed, message: message, step: step} <- bad,
        message,
        do: Mix.shell().error("\n#{step.name} failed:\n#{message}")

    Mix.shell().info("\n#{gate}:\n" <> summary(results))

    if bad != [] do
      auto = results |> fix_plan() |> elem(0)

      hint =
        if auto == [],
          do: "",
          else: "\n`mix fix` runs #{length(auto)} of the fixes: #{Enum.join(auto, "; ")}"

      Mix.raise(
        "#{gate}: #{Enum.count(bad, &(&1.status == :failed))} failed, " <>
          "#{Enum.count(bad, &(&1.status == :blocked))} skipped: " <>
          Enum.map_join(bad, ", ", & &1.step.name) <> hint
      )
    end

    :ok
  end

  # -- fixes ----------------------------------------------------------------

  @doc """
  `{commands, manual}`: the `{:run, command}` fixes of the failed steps, in
  order and once each, and the other failed steps with their fixes.
  """
  @spec fix_plan([Result.t()]) :: {[String.t()], [{String.t(), Step.fix()}]}
  def fix_plan(results) do
    failed = Enum.filter(results, &(&1.status == :failed))

    commands =
      for %Result{step: %Step{fix: {:run, command}}} <- failed, uniq: true, do: command

    manual =
      for %Result{step: %Step{fix: fix, name: name}} <- failed,
          not match?({:run, _}, fix),
          do: {name, fix}

    {commands, manual}
  end

  @doc """
  `mix fix`: runs `precommit`'s steps, then the mechanical fix of every step
  that failed, and repoints archived `# promoted-to:` lines at their target's
  renamed path (`testing/FR-023`), lowers each `test.ceiling`'s hygiene rows to
  their counts (`testing/FR-053`), and writes the tier table from the tier
  registry (`testing/FR-031`). `--golden` also re-records the golden sets
  whose recording moved only volatile fields (`testing/FR-033`). `--dry-run`
  prints the commands instead. A
  ceiling is never a `{:run, _}` fix, so this never raises one.
  """
  def fix(argv) do
    results = run(list(:precommit), changed: :diff)
    Mix.shell().info("\nprecommit:\n" <> summary(results))

    if "--dry-run" not in argv, do: fixes(argv)

    apply_fixes(results, dry_run: "--dry-run" in argv)
  end

  defp golden do
    case Ops.GoldenRepair.fix() |> Ops.GoldenRepair.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  defp lower_hygiene do
    for path <- Ops.Gates.SourceRules.TestHygiene.lower(@root),
        do: Mix.shell().info("lowered: #{path}")
  end

  defp write_tier_table do
    if Mix.Task.get("openspec.check"), do: Mix.Task.run("openspec.check", ["--write-tier-table"])
  end

  defp repoint do
    for %{file: file, to: to} <- Gatehouse.OpenSpec.PromotedPointers.fix(@root),
        do: Mix.shell().info("promoted-to: #{file} -> #{to}")

    case @root |> Gatehouse.OpenSpec.GraderRefs.fix() |> Gatehouse.OpenSpec.GraderRefs.report() do
      "" -> :ok
      report -> Mix.shell().info(String.trim_trailing(report))
    end
  end

  @doc """
  Runs the `{:run, command}` fix of each failed step in `results` from `cd:`
  (the repository root by default) and prints the fixes that need a person.
  `dry_run: true` prints the commands instead.
  """
  def apply_fixes(results, opts \\ []) do
    cd = Keyword.get(opts, :cd, @root)
    {commands, manual} = fix_plan(results)

    for command <- commands do
      if opts[:dry_run] do
        Mix.shell().info("would run: #{command}")
      else
        Mix.shell().info([:cyan, "==> #{command}", :reset])
        {output, status} = System.cmd("/bin/sh", ["-c", command], cd: cd, stderr_to_stdout: true)
        Mix.shell().info(output)
        if status != 0, do: Mix.shell().error("#{command} exited #{status}")
      end
    end

    for {name, fix} <- manual, do: Mix.shell().info("needs you: #{name}: #{fix_text(fix)}")
    if commands == [] and manual == [], do: Mix.shell().info("fix: nothing to fix")
    :ok
  end

  # -- the table ------------------------------------------------------------

  @doc "The gate table the docs hold between the markers."
  @spec table(%{atom() => [Step.t()]}) :: String.t()
  def table(lists) do
    Enum.map_join([precommit: "`mix precommit`", prepush: "`mix prepush`"], "\n", fn {key, title} ->
      rows =
        Enum.map_join(lists[key], "\n", fn step ->
          scoped = if step.scope, do: "diff", else: "whole"
          needs = if step.needs == [], do: "", else: needs_text(step.needs)

          "| `#{step.name}` | #{step.checks} | #{scoped} | #{needs} | #{cell(fix_cell(key, step.fix))} |"
        end)

      "#{title}:\n\n| Step | Checks | Scope | Needs | Fix |\n|---|---|---|---|---|\n#{rows}\n"
    end) <>
      "\n`mix openspec.check`:\n\n| Check | Fix |\n|---|---|\n" <>
      Enum.map_join(lists[:openspec_check], "\n", fn step ->
        "| #{step.name} | #{cell(fix_text(step.fix))} |"
      end) <> "\n"
  end

  defp fix_cell(:precommit, {:run, _} = fix), do: fix_text(fix) <> "; `mix fix` runs it"
  defp fix_cell(_gate, fix), do: fix_text(fix)

  defp needs_text(needs) when length(needs) > 3, do: "all above"
  defp needs_text(needs), do: Enum.map_join(needs, ", ", &"`#{&1}`")

  defp cell(text), do: String.replace(text, "|", "\\|")

  @doc "Every gate list, by name."
  def lists,
    do: %{
      precommit: list(:precommit),
      prepush: list(:prepush),
      openspec_check: list(:openspec_check)
    }

  @doc """
  `mix gates.check`: `:ok`, or `{:error, problems}` naming each step with no
  fix and each step the docs' table lacks or has in excess.
  """
  @spec check(%{atom() => [Step.t()]}, String.t()) :: :ok | {:error, [String.t()]}
  def check(lists, doc) do
    fixless =
      for {gate, steps} <- lists,
          step <- steps,
          blank_fix?(step.fix),
          do: "#{gate} step `#{step.name}` declares no fix"

    region =
      case region(doc) do
        {:ok, region} -> region
        :error -> nil
      end

    drift =
      cond do
        region == nil ->
          ["#{@doc_path} has no #{@start} ... #{@stop} region"]

        region == table(lists) ->
          []

        true ->
          names = for {_, steps} <- lists, step <- steps, uniq: true, do: step.name

          missing =
            Enum.reject(
              names,
              &(String.contains?(region, "| `#{&1}` |") or String.contains?(region, "| #{&1} |"))
            )

          [
            "#{@doc_path}'s gate table differs from the aliases" <>
              if(missing == [], do: "", else: "; it lacks: #{Enum.join(missing, ", ")}")
          ]
      end

    case fixless ++ drift do
      [] -> :ok
      problems -> {:error, problems}
    end
  end

  defp blank_fix?(nil), do: true
  defp blank_fix?({_, text}), do: String.trim(text) == ""
  defp blank_fix?(_), do: true

  defp region(doc) do
    with [_, rest] <- String.split(doc, @start <> "\n", parts: 2),
         [region, _] <- String.split(rest, @stop, parts: 2) do
      {:ok, region}
    else
      _ -> :error
    end
  end

  @doc "`doc` with its region replaced by the current table."
  def write_region(doc, lists) do
    [head, rest] = String.split(doc, @start <> "\n", parts: 2)
    [_, tail] = String.split(rest, @stop, parts: 2)
    head <> @start <> "\n" <> table(lists) <> @stop <> tail
  end

  @doc "`mix gates.check [--write]` over the real lists and `#{@doc_path}`."
  def check_main(argv) do
    Mix.Task.run("compile")
    path = Path.join(@root, @doc_path)
    doc = File.read!(path)
    lists = lists()

    if "--write" in argv do
      File.write!(path, write_region(doc, lists))
      Mix.shell().info("gates.check: wrote the gate table in #{@doc_path}")
    end

    case check(lists, File.read!(path)) do
      :ok ->
        Mix.shell().info("gates.check: every step has a fix and #{@doc_path} lists them all")

      {:error, problems} ->
        Mix.raise("""
        gates.check:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: run `mix gates.check --write`; give a step with no fix a `fix:` in ops/lib/gates.ex
        """)
    end
  end

  # -- steps that are not tasks ---------------------------------------------

  defp packages_compile_alone do
    env = [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(@root, "deps")}]

    for package <- ["axonn_engine", "axonn_platform", "axonn_model_access", "axonn_resource"] do
      case System.cmd("mix", ["compile", "--warnings-as-errors"],
             cd: Path.join(@root, "packages/" <> package),
             env: env,
             stderr_to_stdout: true
           ) do
        {_output, 0} -> Mix.shell().info("#{package}: compiles alone")
        {output, _status} -> Mix.raise("#{package}: compile failed\n" <> output)
      end
    end
  end

  defp package_surface do
    surface = Module.concat([Ops, PackageSurface])
    surface.main([])
  end

  # A subprocess: the sync's `--check` halts the VM when it would write.
  defp usage_rules_synced do
    case System.cmd("mix", ["usage_rules.sync", "--check"], cd: @root, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("#{output}\nThe skills under .claude/skills/ lag their usage rules.")
    end
  end

  # In the app: from the umbrella root, `priv/gettext` resolves against the root.
  @codegen_projects [
    {"packages/axonn_platform", :axonn_platform},
    {"packages/axonn_model_access", :axonn_model_access},
    {"packages/axonn_engine", :axonn_engine},
    {"apps/axonn", :axonn}
  ]

  @doc "Each project that owns migrations, with the app whose `ash_domains` are its own."
  def codegen_projects, do: @codegen_projects

  @doc "The `mix ash.codegen` arguments that check one project's domains against its own snapshots and migrations."
  @spec codegen_args(String.t()) :: [String.t()]
  def codegen_args(dir) do
    {^dir, app} = List.keyfind(@codegen_projects, dir, 0)
    lower = for {_, other} <- @codegen_projects, other != :axonn, other != app, do: other

    domains =
      if app == :axonn,
        do: Application.get_env(:axonn, :ash_domains, []) -- Enum.flat_map(lower, &domains_of/1),
        else: domains_of(app)

    [
      "--check",
      "--domains",
      Enum.map_join(domains, ",", &inspect/1),
      "--snapshot-path",
      Path.join([@root, dir, "priv/resource_snapshots"]),
      "--migration-path",
      Path.join([@root, dir, "priv/repo/migrations"])
    ]
  end

  defp domains_of(app), do: Application.get_env(app, :ash_domains, [])

  defp ash_codegen(dirs) do
    dirs = if dirs == [], do: Enum.map(@codegen_projects, &elem(&1, 0)), else: dirs

    failed =
      for dir <- dirs, not codegen_current?(dir), do: dir

    if failed == [],
      do: :ok,
      else: {:error, "pending code generation in #{Enum.join(failed, ", ")}"}
  end

  defp codegen_current?(dir) do
    Mix.shell().info("ash.codegen --check: #{dir}")
    Mix.Task.get!("ash.codegen").run(codegen_args(dir))
    true
  rescue
    error ->
      Mix.shell().error(Exception.message(error))
      false
  catch
    :exit, _ -> false
  end

  defp gettext_extracted do
    case System.cmd("mix", ["gettext.extract", "--check-up-to-date"],
           cd: Path.join(@root, "apps/axonn_web"),
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {output, _} ->
        Mix.raise("""
        #{output}
        Fix: run `mix gettext.extract --merge` in apps/axonn_web, then translate
        the new msgids in priv/gettext/ru/LC_MESSAGES.
        """)
    end
  end

  defp frozen_corpus do
    script = Path.join(@root, "ops/scripts/check-frozen-corpus.sh")

    if File.exists?(script) do
      case System.cmd(script, [], stderr_to_stdout: true, cd: @root) do
        {_, 0} -> :ok
        {output, _} -> Mix.raise(output)
      end
    else
      Mix.shell().info([:yellow, "#{script} not found; frozen corpus check skipped"])
    end
  end

  defp package_tests(argv) do
    framework = Ops.PackageTests.packages(@root)
    dirs = if argv == [], do: framework, else: Enum.filter(argv, &(&1 in framework))

    all =
      for dir <- dirs,
          {check, finding} <- Ops.PackageTests.report(Path.join(@root, dir)),
          do: {check, dir, finding}

    {hard, reported} = Enum.split_with(all, fn {_, _, finding} -> !finding[:report] end)

    for {check, dir, finding} <- reported,
        do:
          Mix.shell().info([
            :yellow,
            "  reported: #{where(dir, finding)} #{check}: #{finding.detail}"
          ])

    findings =
      for {check, dir, finding} <- hard,
          do: "  #{where(dir, finding)} #{check}: #{finding.detail}"

    if findings == [],
      do: Mix.shell().info("package_tests: #{length(dirs)} packages clean"),
      else: Mix.raise("package tests report:\n" <> Enum.join(findings, "\n"))
  end

  @test_system ~S"ops/lib/|Ops\.(Gates|TestClosure|ProductTests|PackageTests|Mutation|Bookkeeping|ReferenceLayers)|Mix\.Tasks\.(Axonn\.)?Test\."

  defp test_system do
    app = Path.join(@root, "apps/axonn")

    {listed, 0} =
      System.cmd("git", ["grep", "-lE", @test_system, "--", "test/*_test.exs"], cd: app)

    store = Gatehouse.Tests.Store.default(@root)
    graph = Gatehouse.Tests.Affected.graph(@root, store)
    listed = for file <- String.split(listed), do: Path.join("apps/axonn", file)

    case Gatehouse.Tests.Closure.unpassed_in(graph, store, listed) do
      [] ->
        Mix.shell().info("test_system: #{length(listed)} files, every one recorded passing")

      due ->
        selection = Gatehouse.Tests.Affected.selection(graph, store, due)

        tmp = Path.join(System.tmp_dir!(), "axonn-test-system-#{System.pid()}")
        File.mkdir_p!(tmp)

        env = [
          {"MIX_ENV", "test"},
          {"GATEHOUSE_TEST_PASSES", selection.run},
          {"TMPDIR", tmp <> "/"}
        ]

        {out, status} =
          System.cmd("mix", ["test" | Enum.map(due, &Path.relative_to(&1, "apps/axonn"))],
            cd: app,
            env: env,
            into: "",
            stderr_to_stdout: true
          )

        File.rm_rf(tmp)

        IO.write(out)

        if status != 0, do: Mix.raise("test_system: the tests above failed")
    end
  end

  defp package_repeat(runs) do
    packages = Ops.PackageTests.packages(@root)

    changed =
      case Gatehouse.ChangedFiles.list("origin/main") do
        {:ok, paths} ->
          Enum.filter(packages, fn dir ->
            Enum.any?(paths, &String.starts_with?(&1, dir <> "/"))
          end)

        {:error, _} ->
          packages
      end

    reports =
      changed
      |> Task.async_stream(
        fn dir ->
          results =
            Ops.PackageTests.seeded_runs(Path.join(@root, dir), runs,
              side_by_side: true,
              env: [{"MIX_DEPS_PATH", Path.join(@root, "deps")}]
            )

          List.duplicate("  #{dir}: a seed ran no tests", runs - length(results)) ++
            for %{test: test, seed: seed} = report <- Ops.PackageTests.differing(results),
                do: "  #{dir}: #{test} fails with --seed #{seed}\n#{report.detail}"
        end,
        timeout: :infinity,
        max_concurrency: max(length(changed), 1)
      )
      |> Enum.flat_map(fn {:ok, lines} -> lines end)

    if reports == [],
      do: Mix.shell().info("package_repeat: #{length(changed)} changed packages steady"),
      else: Mix.raise("tests whose outcome follows the seed:\n" <> Enum.join(reports, "\n"))
  end

  defp product_tests(argv) do
    paths = argv -- ["--all"]
    whole? = paths == [] or "--all" in argv
    changed = Enum.group_by(paths, &Ops.PackageTests.owner(&1, Ops.ProductTests.apps()))

    apps =
      if whole?, do: Ops.ProductTests.apps(), else: Enum.reject(Map.keys(changed), &is_nil/1)

    added = added_lines(paths)

    all =
      for app <- Enum.sort(apps),
          dir = Path.join(@root, app),
          files = for(path <- Map.get(changed, app, []), do: Path.relative_to(path, app)),
          lines = Map.new(files, &{&1, Map.get(added, Path.join(app, &1), :all)}),
          finding <- product_findings(dir, lines, whole?),
          do: {app, finding}

    {hard, reported} = Enum.split_with(all, fn {_, finding} -> !finding[:report] end)

    for {app, finding} <- reported,
        do: Mix.shell().info([:yellow, "  reported: #{where(app, finding)} #{finding.detail}"])

    links =
      for finding <-
            Gatehouse.OpenSpec.ScenarioLinks.for_diff(@root, if(whole?, do: [], else: paths)),
          do: "  #{finding.file}#{if finding.line, do: ":#{finding.line}"} #{finding.message}"

    findings =
      for({app, finding} <- hard, do: "  #{where(app, finding)} #{finding.detail}") ++ links

    if findings == [],
      do: Mix.shell().info("product_tests: #{length(apps)} apps clean"),
      else: Mix.raise("product tests report:\n" <> Enum.join(findings, "\n"))
  end

  defp product_findings(dir, lines, whole?) do
    over =
      case Ops.ProductTests.check(dir, if(whole?, do: [], else: [changed: Map.keys(lines)])) do
        {:ok, []} -> []
        {:over, findings} -> findings
      end

    scans =
      for finding <- Ops.PackageTests.findings(dir, :sync),
          added_line?(Map.get(lines, finding.file), finding.line),
          do: finding

    over ++ scans
  end

  defp added_line?(nil, _line), do: false
  defp added_line?(:all, _line), do: true
  defp added_line?(lines, line), do: MapSet.member?(lines, line)

  defp added_lines([]), do: %{}

  defp added_lines(paths) do
    {diff, _status} =
      System.cmd(
        "git",
        ["diff", "--unified=0", "--no-color", "--no-ext-diff", "HEAD", "--" | paths],
        cd: @root
      )

    diff
    |> String.split("\n")
    |> Enum.reduce({%{}, nil}, fn line, {acc, file} ->
      case {line, Regex.run(~r/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/, line)} do
        {"+++ b/" <> path, _} ->
          {Map.put_new(acc, path, MapSet.new()), path}

        {_, [_, start | count]} when file != nil ->
          start = String.to_integer(start)
          count = String.to_integer(List.first(count, "1"))

          {Map.update!(acc, file, &MapSet.union(&1, MapSet.new(start..(start + count - 1)//1))),
           file}

        _ ->
          {acc, file}
      end
    end)
    |> elem(0)
  end

  # A file steady under every seed is recorded as steady under the key of its
  # closure's test-tree files, and as a pass under its full key: a lib edit reruns
  # it once in `test.affected`, a test or support edit repeats it here. Files that share the machine (machine-global,
  # `:tmp_dir`, Docker) are left to test.affected, which runs them once.
  @repeat_batch 100

  defp product_repeat(runs) do
    with {:ok, paths} <- Gatehouse.ChangedFiles.list("origin/main") do
      passes = Gatehouse.Tests.Store.default(@root)
      steady = Path.join(Path.dirname(passes), "axonn-test-steady")
      graph = Gatehouse.Tests.Affected.graph(@root, passes)

      affected =
        for {test, _because} <- Gatehouse.Tests.Closure.affected_in(graph, paths),
            Gatehouse.Tests.Closure.app_dir(test) in Ops.ProductTests.apps(),
            do: test

      selected = Gatehouse.Tests.Affected.part(graph, affected, :product)
      global = affected -- selected

      keys = %{
        pass: Gatehouse.Tests.Closure.keys_in(graph, selected),
        steady:
          Gatehouse.Tests.Closure.keys_in(graph, selected, &Gatehouse.Tests.Closure.test_tree?/1)
      }

      due = Enum.reject(selected, &Gatehouse.Tests.Store.passed?(steady, keys.steady[&1]))

      reports =
        for {app, tests} <- Enum.group_by(due, &Gatehouse.Tests.Closure.app_dir/1),
            report <- repeat_files(app, tests, runs, keys, steady, passes),
            do: report

      if reports == [],
        do:
          Mix.shell().info(
            "product_repeat: #{length(selected)} selected product tests steady, " <>
              "#{length(selected) - length(due)} already recorded, " <>
              "#{length(global)} machine-global left to test.affected"
          ),
        else:
          Mix.raise(
            "tests that fail under every seed or follow the seed, and batches no seed ran:\n" <>
              Enum.join(reports, "\n")
          )
    else
      error ->
        Mix.raise("product_repeat: no diff against origin/main: #{inspect(error)}")
    end
  end

  defp repeat_files(app, tests, runs, keys, steady, passes) do
    dir = Path.join(@root, app)
    files = Enum.map(tests, &Path.relative_to(&1, app))

    Mix.shell().info(
      "product_repeat: #{app}, #{length(files)} files x #{runs} seeds side by side"
    )

    batches = tests |> Enum.zip(files) |> Enum.chunk_every(repeat_batch_size())
    env = [{"AXONN_TEST_FRESH_DB", "1"} | assets_decided(app, dir, files)]
    cases = max(div(System.schedulers_online(), runs * 2), 1)

    batches
    |> Enum.with_index(1)
    |> Enum.group_by(fn {_batch, index} -> rem(index - 1, 2) end)
    |> Enum.map(fn {lane, lane_batches} ->
      Task.async(fn ->
        for {batch, index} <- lane_batches,
            report <-
              repeat_batch(app, dir, batch, "#{index}/#{length(batches)}", runs, keys,
                steady: steady,
                passes: passes,
                env: env,
                max_cases: cases,
                first_partition: lane * runs + 1
              ),
            do: report
      end)
    end)
    |> Task.await_many(:infinity)
    |> Enum.concat()
  end

  defp repeat_batch_size do
    case Integer.parse(System.get_env("AXONN_REPEAT_BATCH", "")) do
      {size, ""} when size > 0 -> size
      _ -> @repeat_batch
    end
  end

  defp assets_decided("apps/axonn_web", dir, files) do
    case System.cmd("mix", ["axonn_web.test.assets" | files],
           cd: dir,
           env: [{"MIX_ENV", "test"}],
           stderr_to_stdout: true
         ) do
      {_out, 0} -> :ok
      {out, status} -> Mix.raise("`mix axonn_web.test.assets` exited #{status}:\n#{out}")
    end

    [{"AXONN_WEB_ASSETS_DECIDED", "1"}]
  end

  defp assets_decided(_app, _dir, _files), do: []

  defp repeat_batch(app, dir, batch, label, runs, keys, opts) do
    files = Enum.map(batch, &elem(&1, 1))
    steady = opts[:steady]
    passes = opts[:passes]

    results =
      Ops.PackageTests.seeded_runs(dir, runs,
        files: files,
        side_by_side: true,
        env: opts[:env],
        max_cases: opts[:max_cases],
        first_partition: opts[:first_partition],
        progress: &Mix.shell().info("product_repeat: #{app} batch #{label} " <> &1)
      )

    failed =
      for {_seed, failures} <- results, %{file: file} <- failures, into: MapSet.new(), do: file

    if length(results) == runs do
      for {test, file} <- batch, file not in failed do
        Gatehouse.Tests.Store.record(steady, keys.steady[test])
        Gatehouse.Tests.Store.record(passes, keys.pass[test])
      end
    end

    unstarted =
      if length(results) < runs,
        do: ["  #{app} batch #{label}: #{runs - length(results)} of #{runs} seeds ran no tests"],
        else: []

    always =
      for {seed, failures} <- Enum.take(results, 1),
          %{test: test} <- failures,
          Enum.all?(results, fn {_seed, other} -> Enum.any?(other, &(&1.test == test)) end),
          do: "  #{app}: #{test} fails under every seed, --seed #{seed} among them"

    reports =
      unstarted ++
        always ++
        for %{test: test, seed: seed} = differing <- Ops.PackageTests.differing(results),
            do: "  #{app}: #{test} fails with --seed #{seed}#{starved(differing[:pool])}"

    if reports != [] do
      Mix.shell().info(
        "product_repeat: #{app} batch #{label} ran, from #{app}:\n  " <> Enum.join(files, "\n  ")
      )
    end

    reports
  end

  defp starved(nil), do: ""
  defp starved(pool), do: " (#{pool})"

  defp where(dir, %{file: nil}), do: dir
  defp where(dir, %{file: file, line: nil}), do: "#{dir}/#{file}"
  defp where(dir, %{file: file, line: line}), do: "#{dir}/#{file}:#{line}"

  defp source_rules do
    Ops.Gates.SourceRules.main([])
  end

  defp quarantine do
    {failing, reported} = Ops.Quarantine.main(@root)

    for line <- reported, do: Mix.shell().info([:yellow, "  reported:" <> line])

    case failing do
      [] -> Mix.shell().info("quarantine: clean")
      findings -> Mix.raise("quarantine report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp gate_answers(argv) do
    case Ops.GateAnswers.main(argv) do
      [] -> Mix.shell().info("gate_answers: clean")
      findings -> Mix.raise("gate answers report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp test_put_env(argv) do
    case Ops.TestPutEnv.main(argv) do
      [] -> Mix.shell().info("test_put_env: clean")
      findings -> Mix.raise("test put_env report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp journey_acts(argv) do
    case Ops.JourneyActs.main(argv) do
      [] -> Mix.shell().info("journey_acts: clean")
      findings -> Mix.raise("journey acts report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp canvas_editor_tests do
    package = Path.join(@root, "packages/canvas-editor")
    tests = Path.wildcard(Path.join(package, "test/*.test.js"))

    case System.cmd("node", ["--test" | tests], cd: package, stderr_to_stdout: true) do
      {_output, 0} -> Mix.shell().info("canvas_editor: #{length(tests)} test files green")
      {output, _status} -> Mix.raise("canvas_editor: node --test failed\n" <> output)
    end
  end
end
