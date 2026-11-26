defmodule Ops.DiffScopeTest do
  @moduledoc "`precommit`'s scoped steps run on the changed paths they read, and only those."
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Ops.DiffScope

  defp plan(name, paths, read) when is_binary(name),
    do: plan(Enum.find(Ops.Gates.list(:precommit), &(&1.name == name)), paths, read)

  defp plan(step, paths, read) do
    Gatehouse.Planner.plan(step, paths, &DiffScope.plan(&1, &2, read))
  end

  # `doc_links` reads the Markdown of the agent docs, so it is the one scoped
  # step a Markdown diff runs on (`verification/FR-1083`).
  defp scoped_steps,
    do:
      for(
        step <- Ops.Gates.list(:precommit),
        Gatehouse.Planner.scoped?(step),
        step.name != "doc_links",
        do: step
      )

  @tag subject: "Ops.DiffScope/diff-markdown-alone-runs-none"
  property "a diff of Markdown alone runs none of the scoped steps" do
    # guards: the property built the whole gate list twice per step per run; on a loaded
    # node a hundred runs of that outlasted the test timeout. The steps are built once.
    steps = scoped_steps()

    check all(
            names <-
              uniq_list_of(string(:alphanumeric, min_length: 1), min_length: 1, max_length: 5),
            dir <- member_of(["", "docs/agents/", "openspec/changes/x/", "ops/"]),
            max_runs: 25
          ) do
      paths = Enum.map(names, &(dir <> &1 <> ".md"))
      read = fn _ -> {:ok, "# heading\n"} end

      for step <- steps do
        assert plan(step, paths, read) == :skip, "#{step.name} ran for #{inspect(paths)}"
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
               "packages/lagrange_kernel/priv/resource_snapshots/repo/x/1.json",
               "packages/lagrange_engine/priv/repo/migrations/1_a.exs",
               "packages/lagrange_gen/lib/b.ex"
             ],
             read
           ) == {:run, ["packages/lagrange_engine", "packages/lagrange_kernel"]}

    assert plan("ash_codegen", ["config/config.exs"], read) == {:run, []}
    assert plan("ash_codegen", ["packages/lagrange_resource/lib/a.ex"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/format-runs-on-changed-inputs"
  test "format runs on the changed files it reads, and only those" do
    read = fn _ -> {:ok, ""} end

    paths = [
      "ops/lib/a.ex",
      "README.md",
      "ops/test/b_test.exs",
      "config/dev.exs",
      "packages/gatehouse/lib/c.ex",
      "packages/gatehouse/priv/d.ex",
      "packages/gatehouse/mix.exs"
    ]

    assert plan("format", paths, read) ==
             {:run,
              [
                "ops/lib/a.ex",
                "ops/test/b_test.exs",
                "config/dev.exs",
                "packages/gatehouse/lib/c.ex",
                "packages/gatehouse/mix.exs"
              ]}
  end

  @tag subject: "Ops.DiffScope/shellcheck-runs-changed-scripts"
  test "shellcheck runs on the changed scripts that exist, whole when .shellcheckrc changes" do
    script = "packages/lagrange_host/priv/molecule/a.sh"

    read = fn
      "ops/gone.sh" -> {:error, :enoent}
      _ -> {:ok, ""}
    end

    assert plan("shellcheck", [script, "ops/gone.sh", "README.md"], read) == {:run, [script]}
    assert plan("shellcheck", [".shellcheckrc", script], read) == {:run, []}
    assert plan("shellcheck", ["README.md", "mix.exs"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/ansible-lint-runs-on-the-ansible-tree"
  test "ansible-lint runs when the Ansible tree or its script changes" do
    read = fn _ -> {:ok, ""} end

    assert plan(
             "ansible_lint",
             ["packages/lagrange_host/priv/ansible/roles/base/tasks/main.yml"],
             read
           ) == {:run, []}

    assert plan("ansible_lint", ["ops/scripts/ansible-lint.sh"], read) == {:run, []}
    assert plan("ansible_lint", ["ops/scripts/other.sh", "mix.exs"], read) == :skip
  end

  @tag subject: "testing/FR-1004"
  test "testing/FR-1004 role_render runs when a role, the render helper or its runner changes" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "packages/lagrange_host/priv/ansible/roles/base/tasks/main.yml",
          "packages/lagrange_hosting/priv/ansible/molecule/gateway/molecule.yml",
          "packages/lagrange_host/priv/bin/render-roles.py",
          "packages/lagrange_host/lib/lagrange_host/molecule/render.ex",
          "packages/lagrange_host/lib/mix/tasks/host.scenarios.ex"
        ],
        do: assert(plan("role_render", [path], read) == {:run, []}, path)

    assert plan("role_render", ["ops/scripts/ansible-lint.sh", "mix.exs"], read) == :skip
  end

  @tag subject: "Ops.DiffScope/platform-fr-040-package-surface"
  test "platform/FR-040 package_surface runs on a package, a consumer's source or its module" do
    read = fn _ -> {:ok, ""} end

    for path <- [
          "packages/lagrange_engine/lib/lagrange/engine/run.ex",
          "packages/lagrange_engine/surface.baseline",
          "packages/lagrange_gen/lib/lagrange_gen.ex",
          "packages/gatehouse/lib/gatehouse/package_surface.ex",
          "ops/lib/kit_surface.ex"
        ] do
      assert plan("package_surface", [path], read) == {:run, []}, path
    end

    for path <- ["docs/agents/conventions.md", "ops/tiers.exs"] do
      assert plan("package_surface", [path], read) == :skip, path
    end
  end

  @tag subject: "Ops.DiffScope/format-skips-deleted-file"
  test "format skips a deleted file" do
    assert plan("format", ["ops/lib/gone.ex"], fn _ -> {:error, :enoent} end) == :skip
  end

  defp fixture(root, files) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      inspect([docs: [links: Ops.DocLinks.globs()]], limit: :infinity)
    )

    for {rel, body} <- files do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    root
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1083/S1"
  test "doc_links runs on the changed doc alone and leaves the other doc's link", %{
    tmp_dir: root
  } do
    fixture(root, %{
      "docs/agents/a.md" => "# A\n",
      "docs/agents/broken.md" => "[gone](gone.md)\n"
    })

    read = fn _ -> {:ok, "# A\n"} end
    assert {:run, ["docs/agents/a.md"] = argv} = plan("doc_links", ["docs/agents/a.md"], read)
    assert Gatehouse.DocLinks.findings(root, globs: Ops.DocLinks.globs(), only: argv) == []

    assert plan("doc_links", ["lib/a.ex", "mix.exs"], read) == :skip

    assert plan("doc_links", ["docs/agents/a.md", "README.md"], read) ==
             {:run, ["docs/agents/a.md"]}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1083/S2"
  test "a deleted target runs the step whole", %{tmp_dir: root} do
    fixture(root, %{"docs/agents/b.md" => "[gone](../../packages/x/usage-rules.md)\n"})

    read = fn
      "packages/x/usage-rules.md" -> {:error, :enoent}
      _ -> {:ok, ""}
    end

    assert {:run, []} = plan("doc_links", ["packages/x/usage-rules.md"], read)

    assert [%{file: "docs/agents/b.md", line: 1}] =
             Gatehouse.DocLinks.findings(root, globs: Ops.DocLinks.globs(), only: [])
  end
end
