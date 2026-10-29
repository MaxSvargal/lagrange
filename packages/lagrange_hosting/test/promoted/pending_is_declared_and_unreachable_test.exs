# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.PendingIsDeclaredAndUnreachableTest do
  @moduledoc """
  `declare-the-lifecycles` S11 — `Routing.DomainRegistration`'s `:pending` is
  a declared, closed-set state that no transition ever targets.

  `:pending` is written once, by `attach` (a `create`, not a declared
  transition — it force-writes the attribute via `SetStatusFromKind`, not
  `transition_state`), and every declared transition moves a registration
  *away* from `:pending` (`mark_verified`) or leaves it entirely (`detach`).
  Design.md D5 / Q1 is explicit that this is intentional: `:pending` is
  declared (`extra_states([:pending])`) so it stays a documented, checked
  member of the closed state set rather than a value the `one_of` constraint
  merely happens to allow — not because a transition is expected to reach it.

  The plausible misread this scenario exists to catch is "no transition
  targets `:pending`, so the declaration is dead and should be deleted" —
  deleting it would erase the only recorded evidence of that intent
  (`contract.yaml` S11).
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "Lagrange.Hosting.Routing.DomainRegistration/S11"

  alias Lagrange.Hosting.Routing.DomainRegistration

  test "pending is a declared state of the machine" do
    assert :pending in AshStateMachine.Info.state_machine_all_states(DomainRegistration),
           """
           :pending is no longer a declared state of DomainRegistration's
           state_machine. Design.md D5 requires it stay declared even though no
           transition targets it -- deleting the declaration erases the only
           record of that intent.
           """
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/no-transition-ever-targets-pending"
  test "no transition ever targets pending" do
    targets =
      DomainRegistration
      |> AshStateMachine.Info.state_machine_transitions()
      |> Enum.flat_map(fn transition -> List.wrap(transition.to) end)

    refute :pending in targets,
           """
           A transition now targets :pending. `attach` (a create, not a declared
           transition) is the only thing that is meant to write it -- if a
           transition targets it too, `:pending` is no longer the
           write-once-at-creation state D5 describes.
           """
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/pending-is-still-legal-source"
  test "pending is still a legal source for mark_verified and detach" do
    from_pending =
      DomainRegistration
      |> AshStateMachine.Info.state_machine_transitions()
      |> Enum.filter(fn transition -> :pending in List.wrap(transition.from) end)
      |> Enum.map(& &1.action)
      |> Enum.sort()

    assert from_pending == [:detach, :mark_verified],
           """
           :pending's outgoing edges changed (got #{inspect(from_pending)}). A
           never-verified registration must still be detachable and still be
           the only state `mark_verified` promotes from.
           """
  end
end
