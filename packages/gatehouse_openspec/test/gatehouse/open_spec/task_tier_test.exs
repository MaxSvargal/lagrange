defmodule Gatehouse.OpenSpec.TaskTierTest do
  # protects: verification/FR-9144 a task's tier is a marker the settings name; verification/FR-9145 tiers are assigned by rule at approval and by command
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{ChangeShape, Ready, TaskTiers, Tasks, Tier, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp tasks(lines), do: "## 1. Work\n\n" <> Enum.join(lines, "\n") <> "\n"

  defp tree_change(root, id) do
    Enum.find(Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes, &(&1.id == id))
  end

  defp tiers(root, id), do: Map.new(Tier.assign(root, tree_change(root, id)), &{&1.task, &1})

  @tag scenario: "verification/FR-9144/S1"
  test "an unknown tier is reported with the allowed names", %{tmp_dir: root} do
    config(root, [])

    change(root, "c", %{
      "tasks.md" =>
        tasks([
          "- [ ] 1.1 {tier: cheap} {tokens: 10} Do one.",
          "- [ ] 1.2 {tier: mechanical} {tokens: 10} Do two."
        ])
    })

    assert [finding] = TaskTiers.findings(root)
    assert [finding] == Enum.filter(ChangeShape.findings(root), &(&1.rule == "unknown task tier"))
    assert finding.message =~ "c 1.1"
    assert finding.message =~ "`cheap`"

    for name <- ~w(gate mechanical standard deep), do: assert(finding.message =~ "`#{name}`")
  end

  @tag scenario: "verification/FR-9144/S2"
  test "a product's own tier list", %{tmp_dir: root} do
    config(root, tiers: [:mechanical, :standard])

    change(root, "c", %{
      "tasks.md" =>
        tasks([
          "- [ ] 1.1 {tier: deep} {tokens: 10} Do one.",
          "- [ ] 1.2 {tokens: 10} Do two."
        ])
    })

    assert [finding] = TaskTiers.findings(root)
    assert finding.message =~ "c 1.1: tier `deep`"

    assert [%{task: "1.2", level: :warning}] =
             for(%{kind: :tier} = f <- Ready.change(root, "c"), do: f)
  end

  @tag scenario: "verification/FR-9144/S3"
  test "a marker in backticks is text", %{tmp_dir: root} do
    config(root, [])

    line =
      "- [ ] 1.1 {tier: mechanical} {tokens: 10} Tell the planner to write a `{tier:}` on each task"

    change(root, "c", %{"tasks.md" => tasks([line])})

    assert [%{markers: %{"tier" => "mechanical"}}] = Tasks.parse(line)
    assert Tasks.duplicates(line) == []
    assert for(%{kind: kind} <- Ready.change(root, "c"), kind in [:marker, :tier], do: kind) == []
    assert Tasks.duplicates("- [ ] 1.1 {tier: deep} {tier: standard} x") == ["tier"]
  end

  @tag scenario: "verification/FR-9145/S1"
  test "the rules", %{tmp_dir: root} do
    config(root, deep_capabilities: ["model-access"])

    change(root, "c", %{
      "tasks.md" =>
        tasks([
          "- [ ] 1.1 Update `docs/agents/testing.md`.",
          "- [ ] 2.1 Write `verification/FR-1002/S1` in `lib/foo.ex`.",
          "- [ ] 2.2 Change `lib/bar.ex`.",
          "- [ ] 2.3 {tier: mechanical} Change `lib/baz.ex`.",
          "- [ ] 2.4 Decide the shape.",
          "- [ ] 2.5 Write `verification/FR-1003/S1` in `lib/qux.ex`.",
          "  Scope rows by `tenant_id`.",
          "- [ ] 2.6 {tier: standard} Write `model-access/FR-079/S1` in `lib/acl.ex`.",
          "- [ ] 3.1 {no-behavior: gate runs; no logic} Run the gates."
        ])
    })

    File.write!(
      Path.join(root, "openspec/changes/c/.openspec.yaml"),
      "status: approved\nblast_radius: coupled\n"
    )

    got = tiers(root, "c")

    assert %{
             "1.1" => %{tier: "mechanical"},
             "2.1" => %{tier: "standard"},
             "2.2" => %{tier: "deep"},
             "2.4" => %{tier: "deep"},
             "2.5" => %{tier: "deep"},
             "2.6" => %{tier: "deep", from: "standard", rule: "deep_capabilities"},
             "3.1" => %{tier: "gate"}
           } = got

    refute Map.has_key?(got, "2.3")
    assert Tier.describe("c", got["2.6"]) =~ "deep_capabilities"
  end

  defp tier_task(root, argv) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.tier", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: Gatehouse.Tests.ChildEnv.env([{"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}]),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-9145/S3"
  test "the command prints, then writes the open tasks only", %{tmp_dir: root} do
    config(root, [])

    for id <- ~w(a b) do
      change(root, id, %{
        "tasks.md" =>
          tasks([
            "- [x] 1.1 Update `docs/done.md`.",
            "- [ ] 1.2 Update `docs/agents/testing.md`."
          ])
      })

      File.write!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"), "status: approved\n")
    end

    before = File.read!(Path.join(root, "openspec/changes/a/tasks.md"))

    assert {out, 0} = tier_task(root, [])
    assert out =~ "a 1.2: mechanical"
    assert out =~ "b 1.2: mechanical"
    refute out =~ "1.1"
    assert File.read!(Path.join(root, "openspec/changes/a/tasks.md")) == before

    assert {_out, 0} = tier_task(root, ["--write"])

    for id <- ~w(a b) do
      body = File.read!(Path.join(root, "openspec/changes/#{id}/tasks.md"))
      assert body =~ "- [ ] 1.2 Update `docs/agents/testing.md`. {tier: mechanical}"
      assert body =~ "- [x] 1.1 Update `docs/done.md`.\n"
    end
  end
end
