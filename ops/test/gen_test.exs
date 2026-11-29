defmodule Ops.GenTest do
  use ExUnit.Case, async: true

  alias Ops.Gen

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ids %{
    "coding-loop" => ["fixture-loop/FR-001", "fixture-loop/FR-002"],
    "verification" => ["fixture-ver/FR-001"],
    "deployment" => ["fixture-dep/FR-001"]
  }

  defp gen(root, shape, name, extra \\ []),
    do: Gen.run(shape, name, [root: root, ids: @ids, today: ~D[2026-11-28]] ++ extra)

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git(root, args), do: {_, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp git_init(root) do
    git(root, ~w(init -q -b main))
    git(root, ~w(config user.email t@example.com))
    git(root, ~w(config user.name t))
    git(root, ~w(config commit.gpgsign false))
  end

  defp commit(root, message) do
    git(root, ~w(add -A))
    git(root, ["commit", "-q", "--no-verify", "-m", message])
  end

  defp shell_out(acc \\ []) do
    receive do
      {:mix_shell, :info, [line]} -> shell_out([line | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp read(root, rel), do: File.read!(Path.join(root, rel))

  @tag scenario: "verification/FR-9102/S1"
  test "a change skeleton holds every artifact with its ids and a failing test", %{tmp_dir: root} do
    assert {:ok, %{ids: ids, written: written, left: left}} =
             gen(root, "change", "Do The Thing", requirements: 2)

    assert ids == ["fixture-loop/FR-001", "fixture-loop/FR-002"]
    dir = "openspec/changes/do-the-thing"

    for f <-
          ~w(.openspec.yaml proposal.md design.md tasks.md specs/coding-loop/spec.md proposed/contract.yaml) do
      assert "#{dir}/#{f}" in written
    end

    assert read(root, "#{dir}/.openspec.yaml") =~ "status: draft"
    assert read(root, "#{dir}/.openspec.yaml") =~ "created: 2026-11-28"
    assert read(root, "#{dir}/design.md") =~ "## Evidence"
    assert read(root, "#{dir}/specs/coding-loop/spec.md") =~ "{#fixture-loop/FR-002/S1}"
    contract = read(root, "#{dir}/proposed/contract.yaml")
    assert contract =~ "id: fixture-loop/FR-001/S1"
    assert contract =~ "test: packages/lagrange_loop/test/do_the_thing_test.exs"
    test_src = read(root, "packages/lagrange_loop/test/do_the_thing_test.exs")
    assert test_src =~ "defmodule DoTheThingTest"
    assert test_src =~ ~s|flunk("body not written: fixture-loop/FR-002/S1")|
    assert Enum.any?(left, &(&1 =~ "Evidence"))
  end

  @tag scenario: "verification/FR-9102/S2"
  test "each other shape writes its files, a failing test and a list of what is left", %{
    tmp_dir: root
  } do
    for {shape, name, expect} <- [
          {"source_rule", "no_hand_dates",
           [
             "packages/gatehouse/lib/gatehouse/source_rules/no_hand_dates.ex",
             "packages/gatehouse/test/gatehouse/source_rules/no_hand_dates_test.exs"
           ]},
          {"steward_rule", "rerun_flaky",
           [
             "packages/lagrange_loop/priv/steward_entries/rerun_flaky.exs",
             "packages/lagrange_loop/test/lagrange/loop/steward_rule_rerun_flaky_test.exs"
           ]},
          {"loop_host_task", "seat-sweep",
           [
             "packages/lagrange_host/priv/ansible/roles/loop_host/tasks/seat_sweep.yml",
             "packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-seat-sweep.service.j2",
             "packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-seat-sweep.timer.j2",
             "packages/lagrange_host/test/loop_host_seat_sweep_test.exs"
           ]},
          {"gate_entry", "lint",
           ["packages/lagrange_host/test/loop_host_lane_gate_lint_test.exs"]}
        ] do
      assert {:ok, %{written: written, left: left, ids: [id]}} = gen(root, shape, name)
      assert written == expect
      assert left != []
      test_file = Enum.find(written, &String.ends_with?(&1, "_test.exs"))
      assert read(root, test_file) =~ ~s|flunk("body not written: #{id}/S1|
    end
  end

  @tag scenario: "verification/FR-9103/S1"
  test "a file that exists is never overwritten and nothing else is written", %{tmp_dir: root} do
    put(root, "packages/gatehouse/lib/gatehouse/source_rules/taken.ex", "mine\n")

    assert {:error, message} = gen(root, "source_rule", "taken")
    assert message =~ "source_rules/taken.ex exists"
    assert read(root, "packages/gatehouse/lib/gatehouse/source_rules/taken.ex") == "mine\n"

    refute File.exists?(
             Path.join(root, "packages/gatehouse/test/gatehouse/source_rules/taken_test.exs")
           )
  end

  @tag scenario: "verification/FR-9103/S2"
  test "a bad name and an unknown shape are refused", %{tmp_dir: root} do
    assert {:error, m1} = gen(root, "source_rule", "../escape")
    assert m1 =~ "not a name"
    assert {:error, "no shape nope"} = gen(root, "nope", "x")
    assert Gen.shapes() == ~w(change gate_entry loop_host_task source_rule steward_rule)
  end

  @tag scenario: "verification/FR-9104/S1"
  test "with a change named, the requirement is appended to its delta spec", %{tmp_dir: root} do
    spec = "openspec/changes/mine/specs/deployment/spec.md"

    assert {:ok, %{written: w}} = gen(root, "gate_entry", "lint", change: "mine")
    assert spec in w
    assert read(root, spec) =~ "## ADDED Requirements"
    assert read(root, spec) =~ "### Requirement: `fixture-dep/FR-001`"

    assert {:ok, _} = gen(root, "loop_host_task", "sweep", change: "mine")
    text = read(root, spec)
    assert length(String.split(text, "### Requirement:")) == 3
    assert length(String.split(text, "## ADDED Requirements")) == 2
  end

  @tag scenario: "verification/FR-9105/S1"
  test "without :ids the ids are reserved from the repository's id counter", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    put(root, "openspec/specs/fixture-gen/spec.md", "### Requirement: `fixture-gen/FR-040` x\n")
    git_init(root)
    commit(root, "base")

    assert {:ok, ["fixture-gen/FR-041", "fixture-gen/FR-042"]} =
             Gen.ids("fixture-gen", 2, root: root)

    assert {:ok, ["fixture-gen/FR-043"]} = Gen.ids("fixture-gen", 1, root: root)
  end

  @tag scenario: "verification/FR-9105/S2"
  test "the mix task prints the ids, the files and what is left", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    put(root, ".gatehouse.exs", "[]")
    put(root, "openspec/specs/fixture-cli/spec.md", "### Requirement: `fixture-cli/FR-010` x\n")
    git_init(root)
    commit(root, "base")

    Mix.Tasks.Lagrange.Gen.Change.run(["print-me", "--capability", "fixture-cli", "--root", root])
    out = shell_out()

    assert out =~ "ids: fixture-cli/FR-011"
    assert out =~ "wrote openspec/changes/print-me/proposal.md"
    assert out =~ "left to write:"
    assert_raise Mix.Error, ~r/usage/, fn -> Mix.Tasks.Lagrange.Gen.Change.run([]) end
  end
end
