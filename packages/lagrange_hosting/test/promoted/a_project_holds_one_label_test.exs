# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.AProjectHoldsOneLabelTest do
  @moduledoc """
  S1 — `routing/FR-040/S1`.

  > When an address is allocated for a project that already holds a label, the
  > held label is returned, and no second label is recorded for that project.

  ## Why both halves are asserted, and the second one at the database

  Returning the held label is what a caller sees; recording no second row is
  what makes it true tomorrow. An allocator that walked again and happened to
  land on the same first candidate would satisfy the first assertion for a
  project whose slug is still free — and would diverge the moment the project
  is renamed or its first choice is taken by somebody else in between. The row
  count is read straight from the table rather than through the `for_project`
  read, which is `get?(true)` and would hand back one row out of two without
  saying so.
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag scenario: "routing/FR-040/S1"

  alias Lagrange.Hosting.Routing.Allocate

  test "a second allocation returns the label the project already holds" do
    project = %{id: Ash.UUID.generate(), name: "Sunny Harbor", tenant_id: Ash.UUID.generate()}

    assert {:ok, first} = Allocate.allocate(project)
    assert {:ok, ^first} = Allocate.allocate(project)
    assert {:ok, ^first} = Allocate.allocate(project)

    assert label_count(project.id) == 1
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/held-label-is-returned-even"
  test "the held label is returned even once its slug would no longer be chosen" do
    # The divergence FR-040 says is correct: another project takes the slug this
    # one holds nothing of, and this one is still answered with what it holds.
    project = %{id: Ash.UUID.generate(), name: "Sunny Harbor", tenant_id: Ash.UUID.generate()}
    assert {:ok, "sunny-harbor"} = Allocate.allocate(project)

    renamed = %{project | name: "Quiet Meadow"}

    assert {:ok, "sunny-harbor"} = Allocate.allocate(renamed)
    assert label_count(project.id) == 1
  end

  defp label_count(project_id) do
    %{rows: [[count]]} =
      Repo.query!("select count(*) from routing_project_labels where project_id = $1", [
        Ecto.UUID.dump!(project_id)
      ])

    count
  end
end
