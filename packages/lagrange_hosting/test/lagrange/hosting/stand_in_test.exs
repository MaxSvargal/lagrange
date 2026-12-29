defmodule Lagrange.Hosting.StandInTest do
  @moduledoc "Which commit stands in for a workspace whose merge is open, and when (`sandbox/FR-1593`)."
  use Lagrange.Platform.DataCase, async: true
  # guards: sandbox/FR-1593 -- the merge test reads real git state, which no declaration holds

  import Lagrange.Hosting.Test.ConflictedWorkspace

  alias Lagrange.Hosting.Slots
  alias Lagrange.Hosting.StandIn
  alias Lagrange.Hosting.Test.Generators
  alias Lagrange.Storage.Filesystem

  setup do
    {:ok, root} =
      Filesystem.workspace_path(%{
        tenant_ref: Ash.UUID.generate(),
        environment_ref: Ash.UUID.generate()
      })

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    {:ok, root: root}
  end

  describe "held/1" do
    @tag subject: "sandbox/FR-1593/held-names-the-conflicted-paths"
    test "names the conflicted paths while a file holds a marker", %{root: root} do
      conflicted!(root)
      assert StandIn.held(root) == ["page.txt"]
    end

    @tag subject: "sandbox/FR-1593/held-ends-with-the-markers"
    test "is empty once the file is resolved, with the merge still open", %{root: root} do
      conflicted!(root)
      File.write!(Path.join(root, "page.txt"), "resolved\n")

      assert git(root, ["rev-parse", "--verify", "MERGE_HEAD"]) != ""
      assert StandIn.held(root) == []
    end

    @tag subject: "sandbox/FR-1593/held-needs-an-open-merge"
    test "is empty when no merge is open, whatever an ordinary file holds", %{root: root} do
      conflicted!(root)
      git(root, ["merge", "--abort"])
      assert StandIn.held(root) == []

      File.write!(Path.join(root, "page.txt"), "<<<<<<< ours\n=======\n>>>>>>> theirs\n")
      assert StandIn.held(root) == []
    end
  end

  describe "commit/2" do
    @tag subject: "sandbox/FR-1593/commit-is-the-proven-one"
    test "is the proven commit", %{root: root} do
      conflicted!(root)
      base = git(root, ["rev-parse", "HEAD~1"])
      assert StandIn.commit(record(base), root) == {:ok, base}
    end

    @tag subject: "sandbox/FR-1593/commit-falls-back-to-head"
    test "is HEAD when none is proven or the proven one is gone", %{root: root} do
      conflicted!(root)
      head = git(root, ["rev-parse", "HEAD"])

      assert StandIn.commit(record(nil), root) == {:ok, head}
      assert StandIn.commit(record(String.duplicate("d", 40)), root) == {:ok, head}
    end
  end

  @tag subject: "sandbox/FR-1593/standing-round-trip"
  test "`.slots/standing` holds the commit until it is removed", %{root: root} do
    assert Slots.standing(root) == nil
    assert Slots.unstand(root) == :ok

    assert Slots.stand(root, "abc123") == :ok
    assert Slots.standing(root) == "abc123"
    assert Slots.serving(root) == :root

    assert Slots.unstand(root) == :ok
    assert Slots.standing(root) == nil
  end

  defp record(proven) do
    environment = Generators.environment(target_stack: :elixir)

    if proven,
      do:
        Ash.update!(environment, %{commit_sha: proven, tree_sha: "tree"},
          action: :record_proof,
          authorize?: false
        )

    %{environment_ref: environment.id}
  end
end
