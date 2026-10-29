# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.AReservedOrTakenLabelIsWalkedPastTest do
  @moduledoc """
  S1 — `routing/FR-043/S1`.

  > When a label is allocated for a project whose name reduces to a reserved
  > label, an address is returned, it is not the reserved label, and the same
  > holds when the first candidate is merely held by another project.

  ## Two refusals that must not be one failure

  Reserved and taken are refused in different places on purpose: reserved is a
  fact about the word, known without asking the database, so the candidate never
  becomes a claim; taken is the unique index's answer, known only by trying. The
  requirement is that *both* continue the walk. A test that exercised only one
  of them would pass against an allocator that dropped reserved words and then
  raised on the first collision, which is precisely the shape `FR-041`'s race
  handling forbids.

  The `frames-` case is here because it is the one candidate the platform's
  reserved *prefix* can reach through the tail, and the tail is the thing
  totality rests on.
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag scenario: "routing/FR-043/S1"

  alias Lagrange.Hosting.Routing.Allocate
  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname

  test "a project named after a reserved word gets an address that is not that word" do
    project = %{id: Ash.UUID.generate(), name: "API", tenant_id: Ash.UUID.generate()}

    assert {:ok, label} = Allocate.allocate(project)
    refute label == "api"
    refute NormalizeHostname.reserved_label?(label)
    assert String.starts_with?(label, "api-")
  end

  @tag subject: "Lagrange.Hosting.Routing.Changes.NormalizeHostname/no-reserved-label-is-ever"
  test "no reserved label is ever offered as a candidate" do
    for word <- NormalizeHostname.reserved_labels() do
      candidates = Allocate.candidates(word, Ash.UUID.generate())

      refute word in candidates
      refute Enum.any?(candidates, &NormalizeHostname.reserved_label?/1)
      refute candidates == []
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/project-under-reserved-frame-prefix"
  test "a project under the reserved frame prefix still reaches a tail" do
    # `frames-<hex>` is the design-frame origin's shape. The tail is the only
    # candidate that can land in that namespace, and losing it would lose
    # totality rather than one pretty name.
    project_id = Ash.UUID.generate()
    project = %{id: project_id, name: "Frames", tenant_id: Ash.UUID.generate()}
    candidates = Allocate.candidates(project.name, project_id)

    assert List.last(candidates) == Allocate.tail("Frames", project_id)
    refute NormalizeHostname.reserved_label?(List.last(candidates))

    assert {:ok, label} = Allocate.allocate(project)
    refute NormalizeHostname.reserved_label?(label)
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/first-candidate-another-project-already"
  test "a first candidate another project already holds is walked past" do
    other = %{id: Ash.UUID.generate(), name: "Sunny Harbor", tenant_id: Ash.UUID.generate()}
    assert {:ok, "sunny-harbor"} = Allocate.allocate(other)

    project = %{id: Ash.UUID.generate(), name: "Sunny Harbor", tenant_id: Ash.UUID.generate()}

    assert {:ok, label} = Allocate.allocate(project)
    refute label == "sunny-harbor"
    assert String.starts_with?(label, "sunny-harbor-")
  end
end
