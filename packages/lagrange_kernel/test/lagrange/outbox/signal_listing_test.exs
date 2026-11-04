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
  @inline "Lagrange.Platform.TestSupport.Postings.InlineLedger.recalculate"
  @emitter "Lagrange.Platform.TestSupport.Postings.Document.post"

  defp rows, do: SignalListing.rows([Postings.Document])
  defp row(listener), do: Enum.find(rows(), &(&1.listener == listener))

  @tag scenario: "platform/FR-122/S1"
  test "an inline listener in another domain is refused" do
    assert %{
             emitter: @emitter,
             emitter_domain: Postings.Sales,
             listener_domain: Postings.Ledgers,
             commit_point: :same_commit
           } = row(@inline)

    assert [%{listener: @inline}] = SignalListing.cross_domain(rows())
    assert {:error, [line]} = SignalListing.check(rows(), MapSet.new())
    assert line =~ "Postings.Ledgers"
    assert line =~ "Postings.Sales"
  end

  @tag scenario: "platform/FR-122/S2"
  test "the same listener with the durable delivery passes" do
    assert %{emitter: @emitter, delivery: AshOban.Signals, commit_point: :after_commit} =
             row(@queued)

    refute Enum.any?(SignalListing.cross_domain(rows()), &(&1.listener == @queued))
    assert SignalListing.check(rows(), MapSet.new([{@inline, @emitter}])) == :ok
    assert SignalListing.format(rows()) =~ "#{@queued}\t"
    assert SignalListing.format(rows()) =~ "AshOban.Signals\tafter commit"
  end
end
