defmodule Ops.DiffScope do
  @moduledoc """
  Which diff-scoped `precommit` steps a change can affect, and on what.

  `precommit` runs these steps on the diff; `prepush` runs each of them
  whole, so a trunk push still reads the whole tree.

  | step              | runs when a changed path ...                         | on        |
  |-------------------|------------------------------------------------------|-----------|
  | `gettext`         | is a `.heex`, `.po` or `.pot`, or an `.ex`/`.exs` that calls `gettext`, `dgettext`, `ngettext` or `dngettext` (or is gone) | the app |
  | `format`          | is a formatter input that still exists               | those files |
  | `lint.comments`   | is under `apps/*/lib`, `apps/*/test`, `config/` or `.githooks/`, or a `mix.exs`; a changed `prose.ceiling` runs it whole | those paths |
  | `design.lint`     | is under `apps/axonn_web/`                           | the app   |
  | `lint.template_comments` | is under `packages/axonn_gen/priv/base/`, or is the guide template or the lint | the base template |
  | `assets.stale`    | is under `apps/axonn_web/assets/` or `priv/static/`, or `config/` | the app |
  | `vendor_tailwind` | is under `config/` or the vendored build, or is `mix.lock` or the pin's module | the app |
  | `canvas_editor`   | is under `packages/canvas-editor/`                   | the package |
  | `lint.examples`   | is an `.ex` under `apps/*/lib` or `packages/*/lib`; a changed `untested.ceiling` or `*_examples_test.exs` runs it whole | those files |
  | `lint.tautology`  | is an `.ex` under `apps/*/lib` or `packages/*/lib`, or a `*_examples_test.exs` | the tree  |
  | `lint.max_runs`   | is an `.exs` under `apps/*/test`, `packages/*/test`, or is `max_runs.ceiling` | the tree |
  | `lint.untested_actions` | is an `.ex` under `apps/*/lib`, an `.ex`/`.exs` under `apps/*/test`, or is `untested_actions.ceiling` | the tree |
  | `domain_graph`    | is under `apps/*/lib`, `packages/*/lib`, or is the graph's baseline, module or `ops/contexts.exs` | the graph |
  | `reference_layers` | is under `apps/*/lib`, `packages/*/lib`, or is `ops/contexts.exs` or the check's module or script | the domains |
  | `boundary_opt_outs` | is an `.ex` under `apps/*/lib`, or is the baseline, its module or its script | the tree |
  | `package_surface` | is under a package, or an `.ex`/`.exs` under `apps/*` or `packages/*`, or is the check's module | the packages |
  | `usage_rules`     | is the root `mix.exs` or `mix.lock`, a package's `usage-rules.md`, under its `usage-rules/` or `lib/mix/tasks/`, or under `.claude/skills/` | the skills |
  | `package_tests`   | is under a package's `test/` or its `test.ceiling`; a changed check module runs it whole | those packages |
  | `product_tests`   | is an app's `test/**/*.exs`, `test.ceiling` or `overlap.baseline`, a living spec or an active delta, the unlinked-scenario baseline, or a test or source file of any app or package; a changed check module adds `--all` | those files |
  | `gate_answers`    | is a `*_test.exs` under `apps/*/test`, `packages/*/test`; a changed pipeline source (an `.ex` that declares `gates do`, or is gone) or the check's module runs it whole | those files |
  | `test_put_env`    | is a `*_test.exs` under `apps/*/test`, `packages/*/test`, or an `.ex` under `apps/*/test/support` or `packages/*/test/support`; a changed check module runs it whole | those files |
  | `journey_acts`    | is a journey test under `apps/axonn_web/test/axonn_web/browser` or `journeys`, the hook baseline, an `.ex` under `apps/axonn_web/lib`, the journey kit, or the check's module | the tree |
  | `ash_codegen`     | is under a migration-owning project's `lib/`, `priv/resource_snapshots/` or `priv/repo/migrations/`; a changed `config/` runs it whole | those projects |
  | `migrations.check` | is under an app's or package's `priv/repo/migrations/`, or is the task | the migrations added against `main` |
  | `source_rules`    | is under `apps/*/lib`, `apps/*/dev`, `apps/*/assets/js`, `packages/*/lib`, a `test/` tree or `test.ceiling` of any app or package, the vendored design skill, the event-kind table's test, a `.sh`, or is a rule module | the tree |
  | `shellcheck`      | is a `.sh` that still exists, or is the script | those files |
  | `ansible_lint`    | is under `ops/ansible/`, or is `ops/scripts/ansible-lint.sh` | the Ansible tree |
  | `skill_budget`    | is under `.claude/skills/`, or is `ops/lib/checks.ex` | the skills |

  A deleted `.ex`/`.exs` triggers `gettext`: its msgids may have left the
  catalogue, and its text is gone. Changed paths come from
  `Gatehouse.ChangedFiles.list/1` against `HEAD` (staged and unstaged work).
  """

  @behaviour Gatehouse.Planner

  @steps ~w(gettext format lint.comments lint.template_comments design.lint assets.stale vendor_tailwind canvas_editor lint.examples lint.tautology lint.max_runs lint.untested_actions domain_graph reference_layers boundary_opt_outs package_surface usage_rules package_tests product_tests gate_answers test_put_env journey_acts source_rules shellcheck ansible_lint skill_budget ash_codegen migrations.check)

  @gettext_call ~r/\b(?:d|n|dn|p|dp|pn|dpn)?gettext(?:_noop)?\b/

  # The formatter's inputs: `.formatter.exs` at the root and in each app.
  @format_inputs [
    ~r{\Amix\.exs\z},
    ~r{\Aconfig/[^/]+\.exs\z},
    ~r{\Aapps/[^/]+/[^/]+\.(?:ex|exs|heex)\z},
    ~r{\Aapps/[^/]+/(?:config|dev|lib|test)/.+\.(?:ex|exs|heex)\z},
    ~r{\Aapps/axonn/priv/[^/]+/seeds\.exs\z},
    ~r{\Aapps/axonn/priv/[^/]+/migrations/.+\.exs\z}
  ]

  @lint_comments ~r{\A(?:apps/[^/]+/(?:lib|test)/|config/|\.githooks/|mix\.exs\z|apps/[^/]+/mix\.exs\z)}

  @template_comments ~r{\A(?:packages/axonn_gen/priv/base/|apps/axonn/priv/scaffold/AGENTS\.md\.eex\z|apps/axonn/dev/mix_tasks/lint\.template_comments\.ex\z)}

  @lib_source ~r{\A(?:apps|packages)/[^/]+/lib/.+\.ex\z}

  @untested_ceiling ~r{\Aapps/[^/]+/untested\.ceiling\z}

  @domain_graph ~r{\A(?:(?:apps|packages)/[^/]+/lib/|ops/baselines/domain_graph\.tsv\z|ops/lib/domain_graph\.ex\z|ops/contexts\.exs\z)}

  @context_exports ~r{\A(?:(?:apps|packages)/[^/]+/lib/|ops/contexts\.exs\z|ops/baselines/context_exports\.tsv\z|ops/lib/context_exports\.ex\z|ops/lib/mix/tasks/ops\.context_exports\.ex\z)}
  @reference_layers ~r{\A(?:(?:apps|packages)/[^/]+/lib/|ops/contexts\.exs\z|ops/lib/reference_layers\.ex\z|ops/lib/mix/tasks/ops\.reference_layers\.ex\z)}
  @boundary_opt_outs ~r{\A(?:apps/[^/]+/lib/.+\.ex\z|ops/baselines/boundary_opt_outs\.tsv\z|packages/gatehouse/lib/gatehouse/boundary_opt_outs\.ex\z|packages/gatehouse/lib/mix/tasks/gatehouse\.boundary_opt_outs\.ex\z)}

  @package_surface ~r{\A(?:packages/|apps/[^/]+/(?:lib|test|dev)/.+\.exs?\z|ops/lib/kit_surface\.ex\z)}

  @usage_rules ~r{\A(?:mix\.(?:exs|lock)\z|packages/[^/]+/(?:usage-rules\.md\z|usage-rules/|lib/mix/tasks/)|\.claude/skills/)}

  @package_test ~r{\A(packages/[^/]+)/(?:test/|test\.ceiling\z)}
  @package_tests_tool ~r{\Aops/(?:lib/package_tests\.ex|lib/framework_vocabulary\.ex|baselines/framework_vocabulary\.tsv)\z}

  @product_test ~r{\Aapps/(?:axonn|axonn_web|axonn_admin)/(?:test/.+\.exs|test\.ceiling|overlap\.baseline)\z}
  @product_tests_tool ~r{\Aops/lib/(?:product_tests|package_tests)\.ex\z}
  @scenario_input ~r{\A(?:openspec/specs/|openspec/changes/(?!archive/)[^/]+/specs/|ops/baselines/unlinked_scenarios\.baseline\z|(?:apps|packages)/[^/]+/(?:test|lib|dev|priv/repo)/)}

  @source_rules ~r{\A(?:(?:apps|packages)/[^/]+/(?:lib|test)/|(?:apps|packages)/[^/]+/test\.ceiling\z|apps/[^/]+/(?:dev|assets/js)/|apps/axonn/priv/design/frontend_design/|apps/axonn/test/axonn/engine/event_kind_test\.exs\z|ops/baselines/engine_product_words\.tsv\z|ops/lib/gates/source_rules|ops/lib/domain_graph\.ex\z|.+\.sh\z)}

  @codegen_source ~r{\A(packages/(?:axonn_platform|axonn_model_access|axonn_engine)|apps/axonn)/(?:lib/|priv/resource_snapshots/|priv/repo/migrations/)}

  @migration_source ~r{\A(?:apps|packages)/[^/]+/priv/repo/migrations/}

  @gate_answer_test ~r{\A(?:apps|packages)/[^/]+/test/.+_test\.exs\z}
  @test_support ~r{\A(?:apps|packages)/[^/]+/test/support/.+\.ex\z}
  @gate_source ~r{\A(?:(?:apps|packages)/[^/]+/(?:lib|dev|test/support)/.+\.ex\z)}

  @companion ~r{\Aapps/[^/]+/test/.+_examples_test\.exs\z}

  @test_source ~r{\A(apps|packages)/[^/]+/test/.+\.exs\z|\Aapps/[^/]+/max_runs\.ceiling\z}

  @untested_actions ~r{\Aapps/[^/]+/(?:lib/.+\.ex|test/.+\.exs?)\z|\Aapps/axonn/untested_actions\.ceiling\z}

  @assets ~r{\A(?:apps/axonn_web/assets/|apps/axonn_web/priv/static/|config/|packages/canvas-editor/)}

  @vendor_tailwind ~r{\A(?:config/|apps/axonn/priv/design/vendor/|mix\.lock\z|apps/axonn/lib/axonn/design/(?:vendored_tailwind|skills/output_contract)\.ex\z)}

  @doc "The step names this module scopes."
  def steps, do: @steps

  @doc """
  `:skip` when no changed path can affect `step`, else `{:run, argv}`: the
  extra arguments that narrow it (`[]` runs it on its usual scope).

  `read` returns a path's text, `{:ok, text}` or `{:error, _}` for a file
  that is gone; it defaults to reading from the repository root.
  """
  @spec plan(String.t(), [String.t()], (String.t() -> {:ok, String.t()} | {:error, term()})) ::
          :skip | {:run, [String.t()]}
  def plan(step, paths, read \\ default_reader())

  def plan("gettext", paths, read) do
    if Enum.any?(paths, &gettext_trigger?(&1, read)), do: {:run, []}, else: :skip
  end

  def plan("format", paths, read) do
    paths
    |> Enum.filter(fn path -> Enum.any?(@format_inputs, &Regex.match?(&1, path)) end)
    |> Enum.filter(&match?({:ok, _}, read.(&1)))
    |> run_on()
  end

  def plan("lint.comments", paths, _read) do
    if Enum.any?(paths, &Regex.match?(~r{\Aapps/[^/]+/prose\.ceiling\z}, &1)) do
      {:run, []}
    else
      paths
      |> Enum.filter(&Regex.match?(@lint_comments, &1))
      |> Enum.flat_map(&["--path", &1])
      |> run_on()
    end
  end

  def plan("lint.template_comments", paths, _read),
    do: when_any(paths, &Regex.match?(@template_comments, &1))

  def plan("design.lint", paths, _read),
    do: when_any(paths, &String.starts_with?(&1, "apps/axonn_web/"))

  def plan("assets.stale", paths, _read), do: when_any(paths, &Regex.match?(@assets, &1))

  def plan("vendor_tailwind", paths, _read),
    do: when_any(paths, &Regex.match?(@vendor_tailwind, &1))

  def plan("canvas_editor", paths, _read),
    do: when_any(paths, &String.starts_with?(&1, "packages/canvas-editor/"))

  def plan("lint.examples", paths, read) do
    if Enum.any?(paths, &(Regex.match?(@untested_ceiling, &1) or Regex.match?(@companion, &1))) do
      {:run, []}
    else
      paths
      |> Enum.filter(&(Regex.match?(@lib_source, &1) and match?({:ok, _}, read.(&1))))
      |> Enum.flat_map(&["--path", &1])
      |> run_on()
    end
  end

  def plan("lint.tautology", paths, _read),
    do: when_any(paths, &(Regex.match?(@lib_source, &1) or Regex.match?(@companion, &1)))

  def plan("lint.max_runs", paths, _read), do: when_any(paths, &Regex.match?(@test_source, &1))

  def plan("lint.untested_actions", paths, _read),
    do: when_any(paths, &Regex.match?(@untested_actions, &1))

  def plan("domain_graph", paths, _read), do: when_any(paths, &Regex.match?(@domain_graph, &1))

  def plan("context_exports", paths, _read),
    do: when_any(paths, &Regex.match?(@context_exports, &1))

  def plan("reference_layers", paths, _read),
    do: when_any(paths, &Regex.match?(@reference_layers, &1))

  def plan("boundary_opt_outs", paths, _read),
    do: when_any(paths, &Regex.match?(@boundary_opt_outs, &1))

  def plan("package_surface", paths, _read),
    do: when_any(paths, &Regex.match?(@package_surface, &1))

  def plan("rule_tests", paths, _read),
    do:
      when_any(
        paths,
        &(Regex.match?(@test_source, &1) or
            &1 in ["ops/baselines/rule_tests.tsv", "packages/gatehouse/lib/gatehouse/tests/rule_tests.ex"])
      )

  def plan("usage_rules", paths, _read), do: when_any(paths, &Regex.match?(@usage_rules, &1))

  def plan("source_rules", paths, _read), do: when_any(paths, &Regex.match?(@source_rules, &1))

  def plan("shellcheck", paths, read) do
    if "ops/scripts/shellcheck.sh" in paths do
      {:run, []}
    else
      paths
      |> Enum.filter(&String.ends_with?(&1, ".sh"))
      |> Enum.filter(&match?({:ok, _}, read.(&1)))
      |> run_on()
    end
  end

  def plan("ansible_lint", paths, _read),
    do:
      when_any(
        paths,
        &(String.starts_with?(&1, "ops/ansible/") or &1 == "ops/scripts/ansible-lint.sh")
      )

  def plan("skill_budget", paths, _read),
    do:
      when_any(paths, &(String.starts_with?(&1, ".claude/skills/") or &1 == "ops/lib/checks.ex"))

  def plan("ash_codegen", paths, _read) do
    dirs = for path <- paths, [_, dir] <- [Regex.run(@codegen_source, path)], uniq: true, do: dir

    cond do
      Enum.any?(paths, &String.starts_with?(&1, "config/")) -> {:run, []}
      dirs == [] -> :skip
      true -> {:run, Enum.sort(dirs)}
    end
  end

  def plan("migrations.check", paths, _read),
    do:
      when_any(
        paths,
        &(Regex.match?(@migration_source, &1) or &1 == "apps/axonn/dev/mix_tasks/migrations.check.ex")
      )

  def plan("package_tests", paths, _read) do
    dirs = for path <- paths, [_, dir] <- [Regex.run(@package_test, path)], uniq: true, do: dir

    cond do
      Enum.any?(paths, &Regex.match?(@package_tests_tool, &1)) -> {:run, []}
      dirs == [] -> :skip
      true -> {:run, Enum.sort(dirs)}
    end
  end

  def plan("product_tests", paths, _read) do
    tests =
      Enum.filter(paths, &(Regex.match?(@product_test, &1) or Regex.match?(@scenario_input, &1)))

    cond do
      Enum.any?(paths, &Regex.match?(@product_tests_tool, &1)) -> {:run, ["--all" | tests]}
      tests == [] -> :skip
      true -> {:run, tests}
    end
  end

  def plan("gate_answers", paths, read) do
    tests = Enum.filter(paths, &Regex.match?(@gate_answer_test, &1))

    cond do
      Enum.any?(
        paths,
        &(&1 == "packages/axonn_engine/lib/axonn/engine/gate_answers.ex" or gate_source?(&1, read))
      ) ->
        {:run, []}

      tests == [] ->
        :skip

      true ->
        {:run, tests}
    end
  end

  @journey_acts_input ~r{\A(?:apps/axonn_web/test/axonn_web/(?:browser|journeys)/.+_test\.exs|apps/axonn_web/test/journey_hooks\.uncovered|apps/axonn_web/lib/.+\.ex|packages/axonn_test_kit_web/lib/.+\.ex|ops/lib/journey_acts\.ex)\z}

  def plan("journey_acts", paths, _read) do
    if Enum.any?(paths, &Regex.match?(@journey_acts_input, &1)), do: {:run, []}, else: :skip
  end

  def plan("test_put_env", paths, _read) do
    tests =
      Enum.filter(
        paths,
        &(Regex.match?(@gate_answer_test, &1) or Regex.match?(@test_support, &1))
      )

    cond do
      "ops/lib/test_put_env.ex" in paths -> {:run, []}
      tests == [] -> :skip
      true -> {:run, tests}
    end
  end

  defp gate_source?(path, read) do
    Regex.match?(@gate_source, path) and
      case read.(path) do
        {:ok, text} -> String.contains?(text, "gates do")
        {:error, _gone} -> true
      end
  end

  @doc "Whether one changed path makes the gettext catalogue worth checking."
  def gettext_trigger?(path, read) do
    case Path.extname(path) do
      ext when ext in ~w(.heex .po .pot) ->
        true

      ext when ext in ~w(.ex .exs) ->
        case read.(path) do
          {:ok, text} -> Regex.match?(@gettext_call, text)
          {:error, _gone} -> true
        end

      _ ->
        false
    end
  end

  defp when_any(paths, fun), do: if(Enum.any?(paths, fun), do: {:run, []}, else: :skip)

  defp run_on([]), do: :skip
  defp run_on(argv), do: {:run, argv}

  defp default_reader do
    root = Gatehouse.ChangedFiles.root()
    &File.read(Path.join(root, &1))
  end
end
