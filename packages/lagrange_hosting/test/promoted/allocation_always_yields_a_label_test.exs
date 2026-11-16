# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.AllocationAlwaysYieldsALabelTest do
  @moduledoc """
  S1 — `routing/FR-041/S1`.

  > When a label is allocated for a project, for any project name whatsoever
  > including one that reduces to nothing, a label is returned, and it is a
  > valid DNS label on the configured base domain.

  ## Why a property, and why it allocates for real

  Totality is a claim about *every* name, and the names that break an allocator
  are the ones nobody writes in a test: a name of emoji alone, a name that is
  one hyphen, a name whose slug already ends in the six hexadecimal characters
  the shape ban refuses. The generator produces all three shapes on purpose.

  It goes to the database rather than inspecting the candidate list, because the
  defect this guards is not "the list is empty" -- it is a walk that ends
  without claiming anything. A pure test over `candidates/2` would pass against
  an allocator that returned `{:error, :exhausted}` at the end of it.

  ⚠️ `max_runs` is deliberately low: each run is a write. Totality is not
  established by volume here -- the tail is what establishes it -- so this
  property's job is to reach the shapes, not to iterate.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  @moduletag scenario: "routing/FR-041/S1"

  alias Lagrange.Hosting.Routing.Allocate
  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.Label

  @base "axonn.io"

  property "every project name yields a claimable label" do
    check all(name <- project_name(), max_runs: 30) do
      project = %{id: Ash.UUID.generate(), name: name, tenant_id: Ash.UUID.generate()}

      assert {:ok, label} = Allocate.allocate(project),
             "#{inspect(name)} produced no label"

      assert Label.claimable?(label),
             "#{inspect(label)} (from #{inspect(name)}) is not claimable"

      assert NormalizeHostname.validate(label <> "." <> @base, :derived) == :ok,
             "#{inspect(label)} (from #{inspect(name)}) is not a usable hostname on #{@base}"
    end
  end

  @tag subject:
         "Lagrange.Hosting.Routing.Changes.NormalizeHostname/name-that-transliterates-to-nothing"
  test "a name that transliterates to nothing still gets an address" do
    # The case D4 records: `Slug.slugify/2` answers `nil`, and the walk's own
    # filler plus its tail are what carry the project to an address.
    project = %{id: Ash.UUID.generate(), name: "🙂🙂🙂", tenant_id: Ash.UUID.generate()}

    assert {:ok, label} = Allocate.allocate(project)
    assert Label.claimable?(label)
    assert NormalizeHostname.validate(label <> "." <> @base, :derived) == :ok
  end

  @tag subject: "Lagrange.Hosting.Routing.Label/control-characters-leave-the-label"
  test "a name of control characters gets a usable address, as seed 605095 generated" do
    for name <- ["\b", "a\bb", "\u0007x", <<0>>, "a\u007fb"] do
      project = %{id: Ash.UUID.generate(), name: name, tenant_id: Ash.UUID.generate()}

      assert {:ok, label} = Allocate.allocate(project)
      assert NormalizeHostname.validate(label <> "." <> @base, :derived) == :ok, inspect(label)
    end

    assert Label.from_project_name("a\bb") == "a-b"
    assert Label.from_project_name("\b") == nil
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/walk-ends-at-candidate-no"
  test "the walk ends at a candidate no other project can hold" do
    # The bound is only safe because of what it falls to. Stated separately from
    # the property because a property that never exhausts the list never reaches
    # it.
    project_id = Ash.UUID.generate()
    candidates = Allocate.candidates("Sunny Harbor", project_id)

    assert List.last(candidates) == Allocate.tail("sunny-harbor", project_id)
    assert Label.claimable?(List.last(candidates))
    assert length(candidates) <= Allocate.postfix_attempts() + 2
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/project-whose-every-prettier-candidate"
  test "a project whose every prettier candidate is taken still gets the tail" do
    # The bound's whole safety is what it falls to, and the property above never
    # reaches it: with an empty namespace every project takes its first choice.
    # So this exhausts the walk deliberately -- every candidate but the last is
    # handed to some other project first -- and asserts the tail is what comes
    # back rather than an error.
    project = %{id: Ash.UUID.generate(), name: "Sunny Harbor", tenant_id: Ash.UUID.generate()}

    # ⚠️ The tail is computed here, NOT taken as the last element of the
    # candidate list. Splitting the list would make this test agree with an
    # allocator that has no tail at all -- whatever ended the list would be
    # "the tail", the walk would reach it, and the assertion would pass.
    tail = Allocate.tail("sunny-harbor", project.id)
    prettier = Enum.reject(Allocate.candidates(project.name, project.id), &(&1 == tail))

    for candidate <- prettier do
      assert {:ok, _} =
               Lagrange.Hosting.Routing.claim_project_label(
                 %{
                   project_id: Ash.UUID.generate(),
                   label: candidate,
                   tenant_id: Ash.UUID.generate()
                 },
                 authorize?: false
               )
    end

    assert {:ok, ^tail} = Allocate.allocate(project)
  end

  @tag subject: "Lagrange.Hosting.Routing.Allocate/two-same-named-projects-created"
  test "two same-named projects created back to back get different tails" do
    # \u26a0\ufe0f The regression the migrated `address_test.exs` surfaced.
    # `Lagrange.Hosting.Project` has a `uuid_v7_primary_key`, and a v7 id opens with
    # a millisecond timestamp -- so two projects created in the same stretch of
    # time share their id's leading characters. While the tail was a *prefix* of
    # the id, two same-named projects had the same tail, and the second to
    # exhaust its walk got no label at all.
    #
    # The ids here are `Ash.UUIDv7.generate/0` rather than `Ash.UUID.generate/0`
    # for exactly that reason: the property above uses v4 ids, whose leading
    # characters are random, so it could not have caught this and did not.
    first = Ash.UUIDv7.generate()
    second = Ash.UUIDv7.generate()

    assert binary_part(first, 0, 8) == binary_part(second, 0, 8),
           "the ids no longer share a prefix -- this test is not reaching the case it names"

    refute Allocate.tail("sunny-harbor", first) == Allocate.tail("sunny-harbor", second)
  end

  # Names that a person could plausibly type, plus the three shapes that break
  # naive implementations.
  defp project_name do
    StreamData.one_of([
      StreamData.string(:printable, min_length: 1, max_length: 40),
      StreamData.member_of([
        "🙂",
        "🙂 🙂",
        "---",
        "-",
        "\u{041C}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}",
        "My Facade",
        "App Staging"
      ]),
      StreamData.map(
        StreamData.string([?a..?f, ?0..?9], length: 6),
        &("Project " <> &1)
      )
    ])
  end
end
