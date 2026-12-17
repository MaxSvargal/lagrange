defmodule Gatehouse.TreeVerdictTest do
  @moduledoc "A pass belongs to the checked tree (testing/FR-1217)."
  use ExUnit.Case, async: true
  alias Gatehouse.{Gates, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    git(repo, ~w(init -q -b main))
    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    git(repo, ~w(add .))
    git(repo, ~w(commit -qm checked))
    %{repo: repo, commit: Gates.clean_head(repo), tree: git(repo, ~w(rev-parse HEAD^{tree}))}
  end

  @tag scenario: "testing/FR-1217/S1"
  test "a different commit of the same tree accepts a ledger or a verdict", ctx do
    %{repo: repo, commit: commit, tree: tree} = ctx
    git(repo, ~w(commit --allow-empty -qm reworded))
    next = Gates.clean_head(repo)
    refute commit == next
    write(repo, "prepush\t#{commit}\t#{tree}\tfrom:seat\n")
    assert Gates.passed?(:prepush, next, repo)
    write(repo, "prepush\t#{commit}\n")
    refute Gates.passed?(:prepush, next, repo)
    assert Gates.passed?(:prepush, commit, repo)
    :ok = Verdicts.record(repo, %{gate: "prepush", tree: tree, commit: commit, status: "ok"})
    assert Gates.passed?(:prepush, next, repo)
    refute Gates.passed?(:precommit, next, repo)
  end

  @tag scenario: "testing/FR-1217/S2"
  test "another tree, even on a row with the right commit, is refused", ctx do
    %{repo: repo, commit: commit, tree: tree} = ctx
    :recorded = Gates.record_commit(:prepush, commit, repo)
    File.write!(Path.join(repo, "b"), "b")
    git(repo, ~w(add b))
    git(repo, ~w(commit -qm changed))
    next = Gates.clean_head(repo)
    refute Gates.passed?(:prepush, next, repo)
    write(repo, "prepush\t#{next}\t#{tree}\n")
    refute Gates.passed?(:prepush, next, repo)
  end

  @tag scenario: "testing/FR-1217/S3"
  test "recording a clean alias pass publishes a tree verdict", ctx do
    %{repo: repo, commit: commit, tree: tree} = ctx
    assert :recorded = Gates.record_commit("prepush", commit, repo)
    assert %{"status" => "ok", "commit" => ^commit} = Verdicts.fetch(repo, tree, "prepush")
  end

  @tag scenario: "testing/FR-1217/S4"
  test "an interrupted, blocked or environment run cannot publish a tree verdict" do
    ok = %Gatehouse.Result{status: :ok}
    red = %Gatehouse.Result{status: :failed, message: "a test failed"}
    blocked = %Gatehouse.Result{status: :blocked}
    environment = %Gatehouse.Result{status: :environment, kind: :disk}
    assert Gates.graded?([ok])
    assert Gates.graded?([red, blocked])
    refute Gates.graded?([])
    refute Gates.graded?([ok, blocked])
    refute Gates.graded?([environment])
    refute Gates.graded?([ok, environment, red])
  end

  @tag scenario: "testing/FR-1217/S4"
  test "an ungraded remote end leaves the previous verdict untouched", %{repo: repo, tree: tree} do
    :ok = Verdicts.record(repo, %{tree: tree, gate: "prepush", status: "ok", run: "prior"})
    before = Verdicts.all(repo)

    for code <- [75, 124, 130, 137, 143] do
      line = "lane-gate: run R#{code} of demo, gate prepush, tree #{tree}, exit #{code}"
      assert :ok = Gatehouse.HeavyRun.Remote.settle(%{name: "seat"}, repo, [line])
      assert Verdicts.all(repo) == before
    end

    red = "lane-gate: run R1 of demo, gate prepush, tree #{tree}, exit 1"
    assert :ok = Gatehouse.HeavyRun.Remote.settle(%{name: "seat"}, repo, [red])
    assert %{"run" => "R1", "status" => "failed"} = Verdicts.fetch(repo, tree, "prepush")
  end

  defp write(repo, text) do
    path = Gates.ledger(:prepush, repo)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp git(repo, args) do
    {out, 0} = System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args], cd: repo)
    String.trim(out)
  end
end
