defmodule Lagrange.Loop.SteerReconcileTest do
  # protects: coding-loop/FR-800 the base's file is the truth for a
  # priority steer: a failed record leaves no commit, and a row that
  # disagrees with the base is reconciled to it.
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.Steer
  alias Lagrange.Loop.Store.{Event, Subject}

  defp fixture(dir) do
    root =
      repo!(dir, %{
        "a" => planned(),
        "b" => planned("status: approved\npriority: 1\n"),
        "c" => planned()
      })

    File.cd!(root, fn -> File.cwd!() end)
  end

  defp subject!(root, rev, value) do
    Ash.Seed.seed!(Subject, %{
      repo_root: root,
      subject: "priority",
      value: value,
      rev: rev,
      person: "bo",
      updated_at: DateTime.utc_now()
    })
  end

  defp root_events(root, kind) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == ^kind)
    |> Ash.read!()
  end

  defp tip(root), do: git!(root, ["rev-parse", "main"])

  defp as(person), do: LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => person})

  @tag scenario: "coding-loop/FR-800/S1"
  test "a failed record leaves no commit", %{dir: dir} do
    root = fixture(dir)
    subject!(root, 4, "b 1")
    before = tip(root)
    objects = git!(root, ["rev-list", "--all", "--count"])

    raising = fn _changeset ->
      raise DBConnection.ConnectionError, "connection closed by the test"
    end

    assert {:error, reason} =
             Steer.priority(root, "c", 2, rev: 4, by: :orchestrator, record: raising)

    assert reason =~ "database"
    assert tip(root) == before
    assert git!(root, ["rev-list", "--all", "--count"]) == objects
    assert git!(root, ["for-each-ref", "--contains", before, "--format=%(refname)"]) =~ "main"
    refute git!(root, ["log", "--all", "--format=%s"]) =~ "Set the priority of c"
    assert [_only] = String.split(git!(root, ["worktree", "list"]), "\n", trim: true)

    assert {:ok, %{rev: 4, value: "b 1"}} =
             Ash.get(Subject, %{repo_root: root, subject: "priority"})
  end

  @tag scenario: "coding-loop/FR-800/S2"
  test "a row that disagrees with the base is reconciled", %{dir: dir} do
    root = fixture(dir)
    subject!(root, 31, "a 1")
    write!(root, "openspec/changes/a/.openspec.yaml", "schema: lagrange\npriority: 5\n")
    as("ann")

    assert {:ok, :applied, %{rev: 33, value: "b 1, c 2"}} = Steer.priority(root, "c", 2)

    assert [%{data: %{"old" => "a 1", "new" => "b 1", "commit" => commit}}] =
             root_events(root, "steer_reconciled")

    assert commit =~ ~r/^[0-9a-f]{40}$/
    assert git!(root, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~ "priority: 2"
  end

  @tag scenario: "coding-loop/FR-800/S3"
  test "a reconciled subject refuses a command at the old rev", %{dir: dir} do
    root = fixture(dir)
    subject!(root, 31, "a 1")
    before = tip(root)

    assert {:error, refusal} = Steer.priority(root, "c", 2, rev: 31, by: :orchestrator)
    assert refusal =~ "stale"
    assert refusal =~ "priority is at rev 32"
    assert tip(root) == before
    assert [_] = root_events(root, "steer_reconciled")
  end
end
