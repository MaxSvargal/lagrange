defmodule Ops.DiffScopeTest do
  @moduledoc """
  `precommit`'s gettext step runs if and only if a changed path is a `.heex`,
  `.po` or `.pot`, or an `.ex`/`.exs` that calls `gettext`, `dgettext`,
  `ngettext` or `dngettext` (task 2.2 of
  `keep-only-the-process-checks-that-catch-defects`). Paths are drawn from the
  real tree plus generated gettext-shaped ones; each file's text is generated
  with a known answer, so the oracle below never reads a regex.
  """
  use ExUnit.Case, async: true
  # guards: precommit: a scoped step runs iff the diff touches its trigger set
  use ExUnitProperties

  alias Ops.DiffScope

  @tracked (fn ->
              {out, 0} = System.cmd("git", ["ls-files"], cd: Path.expand("../../../..", __DIR__))
              String.split(out, "\n", trim: true)
            end).()

  @calls [
    ~s[gettext("Save")],
    ~s[dgettext("errors", "is invalid")],
    ~s[ngettext("one file", "%{count} files", n)],
    ~s[dngettext("studio", "one run", "%{count} runs", n)]
  ]

  @plain [
    "defmodule A do\n  def f, do: :ok\nend\n",
    "# settings\nimport Config\nconfig :axonn, x: 1\n",
    ""
  ]

  # A changed file: its path, and its text or `:gone` for a deleted one.
  defp changed_file do
    one_of([
      member_of(@tracked),
      map(
        {member_of(~w(lib/a lib/b/c test/d)), member_of(~w(.heex .po .pot .ex .exs .md .js))},
        fn {base, ext} -> "apps/axonn_web/" <> base <> ext end
      )
    ])
    |> bind(fn path ->
      body =
        frequency([
          {3, map(member_of(@plain), &{:text, &1, false})},
          {2, map(member_of(@calls), &{:text, "defmodule B do\n  #{&1}\nend\n", true})},
          {1, constant({:gone, nil, true})}
        ])

      map(body, fn {kind, text, calls?} -> {path, kind, text, calls?} end)
    end)
  end

  defp plan(name, paths, read) do
    step = Enum.find(Ops.Gates.list(:precommit), &(&1.name == name))
    Gatehouse.Planner.plan(step, paths, &DiffScope.plan(&1, &2, read))
  end

  defp scoped_steps,
    do: for(step <- Ops.Gates.list(:precommit), Gatehouse.Planner.scoped?(step), do: step.name)

  defp reader(files) do
    table = Map.new(files, fn {path, kind, text, _} -> {path, {kind, text}} end)

    fn path ->
      case table[path] do
        {:text, text} -> {:ok, text}
        {:gone, _} -> {:error, :enoent}
      end
    end
  end

  # The trigger set as the task states it, from each file's known answer.
  defp expected?({path, _kind, _text, calls?}) do
    case Path.extname(path) do
      ext when ext in ~w(.heex .po .pot) -> true
      ext when ext in ~w(.ex .exs) -> calls?
      _ -> false
    end
  end

  @tag subject: "Ops.DiffScope/gettext-step-runs-iff-changed"
  property "the gettext step runs iff a changed path is in the trigger set" do
    check all(files <- uniq_list_of(changed_file(), uniq_fun: &elem(&1, 0), max_length: 6)) do
      paths = Enum.map(files, &elem(&1, 0))
      expected = if Enum.any?(files, &expected?/1), do: {:run, []}, else: :skip
      assert plan("gettext", paths, reader(files)) == expected
    end
  end

  @tag subject: "Ops.DiffScope/diff-markdown-alone-runs-none"
  property "a diff of Markdown alone runs none of the scoped steps" do
    check all(
            names <-
              uniq_list_of(string(:alphanumeric, min_length: 1), min_length: 1, max_length: 5),
            dir <- member_of(["", "docs/agents/", "openspec/changes/x/", "apps/axonn_web/"])
          ) do
      paths = Enum.map(names, &(dir <> &1 <> ".md"))
      read = fn _ -> {:ok, "# heading\n"} end

      for step <- scoped_steps(), step != "design.lint" or dir != "apps/axonn_web/" do
        assert plan(step, paths, read) == :skip, "#{step} ran for #{inspect(paths)}"
      end
    end
  end

  @tag subject: "Ops.DiffScope/ash-codegen-runs-touched-projects"
  test "ash_codegen runs for the projects whose resources, snapshots or migrations changed" do
    read = fn _ -> {:ok, ""} end

    assert plan(
             "ash_codegen",
             [
               "packages/lagrange_engine/lib/lagrange/engine/run_event.ex",
               "apps/axonn/priv/resource_snapshots/repo/x/1.json",
               "packages/lagrange_engine/priv/repo/migrations/1_a.exs",
               "apps/axonn_web/lib/b.ex"
             ],
             read
           ) == {:run, ["apps/axonn", "packages/lagrange_engine"]}

    assert plan("ash_codegen", ["config/config.exs"], read) == {:run, []}
    assert plan("ash_codegen", ["packages/lagrange_resource/lib/a.ex"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/migrations-check-runs-on-migrations"
  test "migrations.check runs when a migration or the task changed" do
    read = fn _ -> {:ok, ""} end
    migration = "packages/lagrange_platform/priv/repo/migrations/1_a.exs"

    assert plan("migrations.check", [migration], read) == {:run, []}

    assert plan("migrations.check", ["apps/axonn/dev/mix_tasks/migrations.check.ex"], read) ==
             {:run, []}

    assert plan("migrations.check", ["packages/lagrange_platform/lib/a.ex"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/lint-template-comments-runs-base"
  test "lint.template_comments runs for the base template, the guide template or the lint itself" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "packages/lagrange_gen/priv/base/lib/__app___web/router.ex.eex",
          "apps/axonn/priv/scaffold/AGENTS.md.eex",
          "apps/axonn/dev/mix_tasks/lint.template_comments.ex"
        ] do
      assert plan("lint.template_comments", [path], read) == {:run, []}
    end

    assert plan("lint.template_comments", ["apps/axonn/lib/axonn.ex"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/format-lint-comments-run-changed"
  test "format and lint.comments run on the changed files they read, and only those" do
    read = fn _ -> {:ok, ""} end

    paths = [
      "apps/axonn/lib/axonn/a.ex",
      "README.md",
      "apps/axonn_web/lib/b.heex",
      "config/dev.exs"
    ]

    assert plan("format", paths, read) ==
             {:run, ["apps/axonn/lib/axonn/a.ex", "apps/axonn_web/lib/b.heex", "config/dev.exs"]}

    assert plan("lint.comments", paths, read) ==
             {:run,
              [
                "--path",
                "apps/axonn/lib/axonn/a.ex",
                "--path",
                "apps/axonn_web/lib/b.heex",
                "--path",
                "config/dev.exs"
              ]}
  end

  @tag subject: "Ops.DiffScope/shellcheck-runs-changed-scripts"
  test "shellcheck runs on the changed scripts that exist, whole when the script changes" do
    read = fn
      "ops/gone.sh" -> {:error, :enoent}
      _ -> {:ok, ""}
    end

    assert plan(
             "shellcheck",
             ["ops/host/a.sh", "ops/gone.sh", "README.md"],
             read
           ) ==
             {:run, ["ops/host/a.sh"]}

    assert plan("shellcheck", ["ops/scripts/shellcheck.sh", "ops/host/a.sh"], read) ==
             {:run, []}

    assert plan("shellcheck", ["README.md", "mix.exs"], read) == :skip
    assert plan("source_rules", ["ops/host/a.sh"], read) == {:run, []}
  end

  @tag subject: "Ops.DiffScope/ansible-lint-runs-on-the-ansible-tree"
  test "ansible-lint runs when the Ansible tree or its script changes" do
    read = fn _ -> {:ok, ""} end

    assert plan("ansible_lint", ["packages/lagrange_host/priv/ansible/roles/base/tasks/main.yml"], read) ==
             {:run, []}

    assert plan("ansible_lint", ["ops/scripts/ansible-lint.sh"], read) == {:run, []}
    assert plan("ansible_lint", ["ops/host/deploy.sh", "mix.exs"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/prewarm-lock-runs-on-its-inputs"
  test "the prewarm lock check runs when the prebuilt inputs, the pin or the build script change" do
    read = fn _ -> {:ok, ""} end

    for path <- ~w(docker/sandbox-prewarm/mix.exs docker/sandbox-prewarm/mix.lock mise.toml
                   ops/ansible/roles/runtime/files/prewarm-build.sh) do
      assert plan("prewarm_lock", [path], read) == {:run, []}
    end

    assert plan("prewarm_lock", ["ops/host/deploy.sh"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/skill-budget-runs-on-skills"
  test "the skill budget runs when a skill or its check changes" do
    read = fn _ -> {:ok, ""} end

    assert plan("skill_budget", [".claude/skills/axonn/SKILL.md"], read) == {:run, []}

    assert plan("skill_budget", ["packages/gatehouse/lib/gatehouse/skill_budget.ex"], read) ==
             {:run, []}

    assert plan("skill_budget", [".gatehouse.exs"], read) == {:run, []}
    assert plan("skill_budget", [".claude/settings.json", "README.md"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/editor-engine-s-tests-run"
  test "the editor engine's tests run only when its package changed" do
    read = fn _ -> {:ok, ""} end

    assert plan("canvas_editor", ["apps/axonn_web/assets/canvas-editor/src/drop.js"], read) ==
             {:run, []}

    assert plan("canvas_editor", ["apps/axonn_web/assets/js/app.js", "README.md"], read) ==
             :skip
  end

  @tag subject: "Ops.DiffScope/lint-comments-reads-test-files"
  test "lint.comments reads test files and hooks, and runs whole for a ceiling" do
    read = fn _ -> {:ok, ""} end

    assert plan(
             "lint.comments",
             ["apps/axonn/test/a_test.exs", ".githooks/pre-push"],
             read
           ) ==
             {:run, ["--path", "apps/axonn/test/a_test.exs", "--path", ".githooks/pre-push"]}

    assert plan(
             "lint.comments",
             ["apps/axonn/lib/a.ex", "apps/axonn/prose.ceiling"],
             read
           ) ==
             {:run, []}
  end

  @tag subject: "Ops.DiffScope/examples-lints-read-library-sources"
  test "the examples lints read library sources and companions" do
    read = fn _ -> {:ok, ""} end
    lib = "apps/axonn/lib/axonn/billing/ledger.ex"
    companion = "apps/axonn/test/axonn/billing/ledger_withdraw_examples_test.exs"

    assert plan("lint.examples", [lib, "README.md"], read) == {:run, ["--path", lib]}
    assert plan("lint.examples", [lib, companion], read) == {:run, []}
    assert plan("lint.examples", ["apps/axonn/untested.ceiling"], read) == {:run, []}
    assert plan("lint.examples", ["apps/axonn/test/a_test.exs"], read) == :skip
    assert plan("lint.tautology", [companion], read) == {:run, []}
    assert plan("lint.tautology", ["config/test.exs"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/max-runs-lint-reads-test"
  test "the max_runs lint reads test sources and its ceiling (verification/FR-019)" do
    read = fn _ -> {:ok, ""} end

    assert plan("lint.max_runs", ["apps/axonn/test/a_test.exs"], read) == {:run, []}

    assert plan("lint.max_runs", ["packages/lagrange_resource/test/b_test.exs"], read) ==
             {:run, []}

    assert plan("lint.max_runs", ["apps/axonn/max_runs.ceiling"], read) == {:run, []}
    assert plan("lint.max_runs", ["apps/axonn/lib/axonn/a.ex"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/verification-fr-055-s2-skills"
  test "verification/FR-055/S2 the skills sync reads every input the generator reads" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "mix.exs",
          "mix.lock",
          "packages/lagrange_resource/usage-rules.md",
          "packages/lagrange_resource/usage-rules/examples.md",
          "packages/lagrange_gen/lib/mix/tasks/lagrange.gen.app.ex",
          ".claude/skills/axonn-framework/SKILL.md"
        ] do
      assert plan("usage_rules", [path], read) == {:run, []}, path
    end

    assert plan("usage_rules", ["apps/axonn/lib/axonn/webhooks/webhook.ex"], read) ==
             :skip

    assert plan("usage_rules", ["apps/axonn/mix.exs"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/platform-fr-032-reference-layers"
  test "platform/FR-032 reference_layers runs on a resource or its own inputs, never on docs" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "apps/axonn/lib/axonn/hosting/project.ex",
          "packages/lagrange_resource/lib/lagrange_resource.ex",
          "ops/contexts.exs",
          "ops/lib/reference_layers.ex",
          "ops/lib/mix/tasks/ops.reference_layers.ex"
        ] do
      assert plan("reference_layers", [path], read) == {:run, []}, path
    end

    for path <- ["docs/agents/conventions.md", "apps/axonn/priv/repo/migrations/x.exs"] do
      assert plan("reference_layers", [path], read) == :skip, path
    end
  end

  @tag subject: "Ops.DiffScope.plan/3"
  test "testing/FR-015 product_tests reads the apps' test trees and keeps them under a tool change" do
    read = fn _ -> {:ok, ""} end
    test = "apps/axonn_admin/test/a_test.exs"

    assert plan("product_tests", [test, "README.md"], read) == {:run, [test]}

    assert plan("product_tests", ["apps/axonn_web/test.ceiling"], read) ==
             {:run, ["apps/axonn_web/test.ceiling"]}

    assert plan("product_tests", ["ops/lib/product_tests.ex", test], read) ==
             {:run, ["--all", test]}

    assert plan("product_tests", ["apps/axonn/lib/axonn.ex"], read) ==
             {:run, ["apps/axonn/lib/axonn.ex"]}

    assert plan("product_tests", ["README.md"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/platform-fr-040-package-surface"
  test "platform/FR-040 package_surface runs on a package, a consumer's source or its module" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "packages/lagrange_engine/lib/lagrange/engine/run.ex",
          "packages/lagrange_engine/surface.baseline",
          "apps/axonn_web/test/axonn_web/page_test.exs",
          "packages/lagrange_gen/lib/lagrange_gen.ex",
          "packages/gatehouse/lib/gatehouse/package_surface.ex",
          "ops/lib/kit_surface.ex"
        ] do
      assert plan("package_surface", [path], read) == {:run, []}, path
    end

    for path <- ["docs/agents/conventions.md", "apps/axonn/priv/repo/migrations/x.exs"] do
      assert plan("package_surface", [path], read) == :skip, path
    end
  end

  @tag subject: "Ops.DiffScope/format-skips-deleted-file"
  test "format skips a deleted file" do
    assert plan("format", ["apps/axonn/lib/gone.ex"], fn _ -> {:error, :enoent} end) ==
             :skip
  end
end
