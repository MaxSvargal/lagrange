defmodule Lagrange.Loop.ClaimDerivationTest do
  @moduledoc """
  `coding-loop/FR-402`: a change's claim holds a `path:` lock for each path
  its open tasks name and a `req:` lock for each requirement its spec
  deltas modify, remove or rename; paths conflict on a prefix, added
  requirements are not claimed.
  """
  # protects: coding-loop/FR-402
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Locks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp change(root, name, tasks, spec \\ nil) do
    dir = Path.join([root, "openspec", "changes", name])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "tasks.md"), "## 1. Work\n\n" <> tasks)

    if spec do
      File.mkdir_p!(Path.join([dir, "specs", "verification"]))
      File.write!(Path.join([dir, "specs", "verification", "spec.md"]), spec)
    end

    name
  end

  defp requirement(section, id),
    do: """
    ## #{section} Requirements

    ### Requirement: `#{id}` - a requirement

    Text SHALL hold.

    #### Scenario: one {##{id}/S1}
    - **WHEN** it runs
    - **THEN** it holds
    """

  @tag scenario: "coding-loop/FR-402/S1"
  @tag subject: "coding-loop/FR-402/S1/two-changes-on-one-file"
  test "a task's file and another task's directory conflict, naming both paths", %{tmp_dir: root} do
    a = change(root, "a", "- [ ] 1.1 Edit `packages/lagrange_loop/lib/lagrange/loop/locks.ex`.\n")
    b = change(root, "b", "- [ ] 1.1 Edit `packages/lagrange_loop/lib/lagrange/loop` modules.\n")

    assert "path:packages/lagrange_loop/lib/lagrange/loop/locks.ex" in Locks.claim(root, a)

    assert {lock, "lane/b"} =
             Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])

    assert lock =~ "path:packages/lagrange_loop/lib/lagrange/loop/locks.ex"
    assert lock =~ "path:packages/lagrange_loop/lib/lagrange/loop"
    assert Locks.describe(lock) =~ "packages/lagrange_loop/lib/lagrange/loop/locks.ex"
  end

  @tag scenario: "coding-loop/FR-402/S2"
  @tag subject: "coding-loop/FR-402/S2/two-changes-modify-one-requirement"
  test "two changes modifying one requirement conflict on its req lock", %{tmp_dir: root} do
    a =
      change(
        root,
        "a",
        "- [ ] 1.1 Edit `ops/a.ex`.\n",
        requirement("MODIFIED", "verification/FR-005")
      )

    b =
      change(
        root,
        "b",
        "- [ ] 1.1 Edit `ops/b.ex`.\n",
        requirement("MODIFIED", "verification/FR-005")
      )

    assert {"req:verification/FR-005", "lane/b"} =
             Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])
  end

  @tag scenario: "coding-loop/FR-402/S3"
  @tag subject: "coding-loop/FR-402/S3/added-requirements-do-not-conflict"
  test "changes that only add requirements on disjoint paths do not conflict", %{tmp_dir: root} do
    a =
      change(
        root,
        "a",
        "- [ ] 1.1 Edit `ops/a.ex`.\n",
        requirement("ADDED", "fixture-verification/FR-9001")
      )

    b =
      change(
        root,
        "b",
        "- [ ] 1.1 Edit `ops/b.ex`.\n- [x] 1.2 Edit `ops/a.ex`.\n",
        requirement("ADDED", "fixture-verification/FR-9002")
      )

    refute Enum.any?(Locks.claim(root, a), &String.starts_with?(&1, "req:"))
    assert Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}]) == nil
  end
end
