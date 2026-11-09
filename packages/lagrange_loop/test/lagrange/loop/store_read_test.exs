defmodule Lagrange.Loop.StoreReadTest do
  # protects: a loop's stored rows read back through Ash, so `log` lists
  # runs whose radius and loops whose outcome the database holds as text.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Repo
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @tag scenario: "coding-loop/FR-234/S4"
  test "a run's radius and a loop's outcome stored as text read back as atoms" do
    loop_id = Ecto.UUID.generate()

    {:ok, loop_bin} = Ecto.UUID.dump(loop_id)

    Repo.query!(
      "INSERT INTO loops (id, repo_root, changes, outcome, inserted_at) VALUES ($1, 'r', ARRAY['c'], 'waiting', now())",
      [loop_bin]
    )

    Repo.query!(
      "INSERT INTO task_runs (id, loop_id, repo_root, change, task, branch, radius, state, inserted_at) VALUES ($1, $2, 'r', 'c', '1.1', 'b', 'coupled', 'running', now())",
      [Ecto.UUID.dump!(Ecto.UUID.generate()), loop_bin]
    )

    assert [%{outcome: :waiting}] = Ash.read!(Loop)
    assert [%{radius: :coupled}] = Ash.read!(TaskRun)
  end

  @tag scenario: "coding-loop/FR-234/S4"
  test "every atom the store keeps names its closed set, so a fresh VM can load it" do
    for resource <- [Loop, TaskRun],
        %{type: Ash.Type.Atom} = attr <- Ash.Resource.Info.attributes(resource) do
      assert [_ | _] = attr.constraints[:one_of], "#{inspect(resource)}.#{attr.name}"
    end
  end
end
