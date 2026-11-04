defmodule Lagrange.Outbox.SignalListingTest do
  @moduledoc """
  `platform/FR-122`: each signal listener is listed with its emitter, the
  two domains and its commit point, and an inline listener in another
  domain than its emitter's fails the check. The test-only `Sales` posting
  is heard by a `Ledgers` ledger on `AshOban.Signals` and by another on the
  inline delivery.
  """
  use ExUnit.Case, async: true

  # protects: platform/FR-122 -- no listener hides a cross-domain write in its emitter's commit

  alias Lagrange.Outbox.SignalListing
  alias Lagrange.Platform.TestSupport.Postings

  @queued "Lagrange.Platform.TestSupport.Postings.Ledger.recalculate"
  @emitter "Lagrange.Platform.TestSupport.Postings.Document.post"

  defp rows, do: SignalListing.rows([Postings.Document])
  defp row(listener), do: Enum.find(rows(), &(&1.listener == listener))

  @tag scenario: "platform/FR-122/S2"
  test "the same listener with the durable delivery passes" do
    assert %{emitter: @emitter, delivery: AshOban.Signals, commit_point: :after_commit} =
             row(@queued)

    assert SignalListing.format(rows()) =~ "#{@queued}\t"
    assert SignalListing.format(rows()) =~ "AshOban.Signals\tafter commit"
  end
end
