defmodule Lagrange.Loop.PriorityAlreadyAppliedTest do
  # protects: coding-loop/FR-801 setting the value already on the base is
  # already applied: no commit, no hook, exit 0.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Steer
  alias Lagrange.Loop.Store.Subject

  defp fixture(dir, meta) do
    root = repo!(dir, %{"c" => planned("status: approved\n" <> meta), "d" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)
    marker = Path.join(dir, "hook-ran")
    hooks = Path.join(dir, "hooks")
    write!(hooks, "pre-commit", "#!/bin/sh\ntouch #{marker}\n")
    File.chmod!(Path.join(hooks, "pre-commit"), 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    {root, marker}
  end

  defp subject!(root, rev) do
    Ash.Seed.seed!(Subject, %{
      repo_root: root,
      subject: "priority",
      value: Steer.order_at(root, git!(root, ["rev-parse", "main"])),
      rev: rev,
      person: "bo",
      updated_at: DateTime.utc_now()
    })
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  @tag scenario: "coding-loop/FR-801/S1"
  test "a repeat of an applied priority runs no hook", %{dir: dir} do
    {root, marker} = fixture(dir, "priority: 1\n")
    subject!(root, 7)
    before = git!(root, ["rev-parse", "main"])
    write!(root, "openspec/changes/c/.openspec.yaml", "schema: lagrange\npriority: 4\n")

    out = loop!(root, ["priority", "c", "1", "--by", "orchestrator", "--rev", "7"])

    assert out =~ "c: priority 1 already applied, priority at rev 7"
    refute File.exists?(marker)
    assert git!(root, ["rev-parse", "main"]) == before
  end

  @tag scenario: "coding-loop/FR-801/S2"
  test "none on a change without a priority is already applied", %{dir: dir} do
    {root, marker} = fixture(dir, "")
    before = git!(root, ["rev-parse", "main"])

    assert {:ok, :already_applied, _row} = Steer.priority(root, "c", :none)
    refute File.exists?(marker)
    assert git!(root, ["rev-parse", "main"]) == before
  end
end
