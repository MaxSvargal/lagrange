defmodule Ops.GateFreezeTest do
  @moduledoc """
  The step freeze (`verification/FR-1175`): over fixture repositories whose
  base and head each hold a step list, and over this tree.
  """
  # guards: ops/baselines/gate_steps.tsv, the step list matches Ops.Gates and no step lands during the freeze
  use ExUnit.Case, async: true

  @moduletag closure: :tree
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../../..", __DIR__)
  @freeze "openspec/changes/end-every-gate-warning/.openspec.yaml"
  @log "host 217.194.148.240 commit 4f2a9c1e at 2026-11-12 03:14: step c failed\n"

  defp git!(dir, args) do
    identity = ["-c", "user.name=t", "-c", "user.email=t@t"]
    {out, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp write(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end
  end

  defp rows(names), do: for(name <- names, do: {"precommit", name})

  # A base on `main` listing `a` and `b`, the freeze open, and a topic branch.
  defp fixture(dir, head_files) do
    write(dir, [
      {Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b)))},
      {@freeze, "schema: lagrange\nstatus: approved\n"}
    ])

    git!(Path.dirname(dir), ["init", "--quiet", "--initial-branch=main", dir])
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "--quiet", "-m", "base"])
    git!(dir, ["checkout", "--quiet", "-b", "topic"])
    write(dir, head_files)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "--quiet", "-m", "head"])
    dir
  end

  defp incident(log), do: "schema: lagrange\ngate_incident: [{step: c, log: #{log}}]\n"

  @tag scenario: "verification/FR-1175/S1"
  test "a step added with nothing removed fails naming it", %{tmp_dir: tmp} do
    dir = fixture(tmp, [{Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))}])

    assert [finding] = Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main")
    assert finding =~ "`c`"
    assert finding =~ "gate_incident:"
    assert finding =~ "remove a step"
  end

  @tag subject: "verification/FR-1175/S1/a-stale-local-base-reads-the-list-from-its-upstream"
  test "a stale local base reads the step list where HEAD left its upstream", %{tmp_dir: tmp} do
    dir = fixture(tmp, [{Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))}])
    git!(dir, ["remote", "add", "up", dir])
    git!(dir, ["config", "branch.main.remote", "up"])
    git!(dir, ["config", "branch.main.merge", "refs/heads/main"])
    git!(dir, ["update-ref", "refs/remotes/up/main", "HEAD"])

    assert Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main") == []
  end

  @tag scenario: "verification/FR-1175/S2"
  test "a step whose server incident is cited passes", %{tmp_dir: tmp} do
    dir =
      fixture(tmp, [
        {Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))},
        {"openspec/changes/add-c/.openspec.yaml", incident("evidence/prepush.log")},
        {"openspec/changes/add-c/evidence/prepush.log", @log}
      ])

    assert Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main") == []
  end

  @tag scenario: "verification/FR-1175/S3"
  test "a step replacing a removed one passes", %{tmp_dir: tmp} do
    dir = fixture(tmp, [{Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a c)))}])

    assert Ops.GateFreeze.findings(dir, rows(~w(a c)), "main") == []
  end

  @tag scenario: "verification/FR-1175/S3"
  test "a step moved to another gate is no addition", %{tmp_dir: tmp} do
    moved = [{"precommit", "a"}, {"prepush", "b"}]
    dir = fixture(tmp, [{Ops.GateFreeze.path(), Ops.GateFreeze.render(moved)}])

    assert Ops.GateFreeze.findings(dir, moved, "main") == []
  end

  @tag scenario: "verification/FR-1175/S4"
  test "a cited log that is missing fails naming the step and the path", %{tmp_dir: tmp} do
    dir =
      fixture(tmp, [
        {Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))},
        {"openspec/changes/add-c/.openspec.yaml", incident("evidence/prepush.log")}
      ])

    assert [finding] = Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main")
    assert finding =~ "`c`"
    assert finding =~ "evidence/prepush.log is missing"
  end

  @tag scenario: "verification/FR-1175/S4"
  test "a cited log naming no host, commit and time does not cite", %{tmp_dir: tmp} do
    dir =
      fixture(tmp, [
        {Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))},
        {"openspec/changes/add-c/.openspec.yaml", incident("evidence/prepush.log")},
        {"openspec/changes/add-c/evidence/prepush.log", "it was red\n"}
      ])

    assert [finding] = Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main")
    assert finding =~ "names no host, commit and time"
  end

  @tag scenario: "verification/FR-1175/S5"
  test "with the freeze over only the list is checked", %{tmp_dir: tmp} do
    dir = fixture(tmp, [{Ops.GateFreeze.path(), Ops.GateFreeze.render(rows(~w(a b c)))}])
    File.rm_rf!(Path.join(dir, Path.dirname(@freeze)))

    assert Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main") == []

    File.write!(Path.join(dir, Ops.GateFreeze.path()), Ops.GateFreeze.render(rows(~w(a b))))
    assert [missing | _] = Ops.GateFreeze.findings(dir, rows(~w(a b c)), "main")
    assert missing =~ "`c` (precommit) is a step of Ops.Gates with no row"
  end

  test "this tree's step list matches Ops.Gates and adds no step during the freeze" do
    assert Ops.GateFreeze.findings(@root, Ops.GateFreeze.listed()) == []
  end
end
