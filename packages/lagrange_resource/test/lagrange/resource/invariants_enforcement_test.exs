defmodule Lagrange.Resource.InvariantsEnforcementTest do
  @moduledoc "`platform/FR-128`: enforcement follows the tenant, and a report reaches the product."
  use Lagrange.Resource.Test.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Resource.Invariants.Issue
  alias Lagrange.Resource.Test.InvariantFixtures.{SettledGrant, Sink}

  defmodule Failing do
    @moduledoc false
    @behaviour Lagrange.Resource.Invariants.Sink

    @impl true
    def report(_issue), do: raise("the sink is down")
  end

  setup do
    sink(Sink)
  end

  @tag scenario: "platform/FR-128/S1"
  @tag subject: "platform/FR-128/S1/one-tenant-s-breaking-draw-commits-with-an"
  test "one tenant's breaking draw commits with an issue, another's is refused with none" do
    accepted = grant("a", 5)
    id = accepted.id

    assert {:ok, %{credits_left: -5}} = draw(accepted, 10, actor: %{name: "ada"})
    assert left(accepted) == -5

    assert_received {:issue,
                     %Issue{
                       invariant: "Lagrange.Resource.Test.InvariantFixtures.SettledGrant.settled",
                       on: SettledGrant,
                       key: ^id,
                       values: %{"credits_left" => -5},
                       tenant: "a",
                       action: :draw,
                       actor: %{name: "ada"}
                     }}

    refused = grant("b", 5)

    assert {:error, %Ash.Error.Invalid{} = error} = draw(refused, 10)
    assert Exception.message(error) =~ "No credits left."
    assert left(refused) == 5
    refute_received {:issue, _issue}
  end

  @tag scenario: "platform/FR-128/S1"
  @tag subject: "platform/FR-128/S1/a-bulk-draw-hands-over-one-issue-per-broken-row"
  test "a bulk draw hands over one issue per broken row" do
    broken = Enum.map([grant("a", 5), grant("a", 6)], & &1.id)
    grant("a", 20)

    assert %Ash.BulkResult{status: :success} =
             SettledGrant
             |> Ash.Query.for_read(:read, %{}, tenant: "a")
             |> Ash.bulk_update(:draw, %{credits: 10}, tenant: "a", return_errors?: true)

    for id <- broken, do: assert_received({:issue, %Issue{key: ^id}})
    refute_received {:issue, _issue}
  end

  @tag scenario: "platform/FR-128/S1"
  @tag subject: "platform/FR-128/S1/an-action-rolled-back-after-the-check-hands"
  test "an action rolled back after the check hands nothing over" do
    grant = grant("a", 5)

    assert {:error, _error} =
             Ash.update(grant, %{credits: 10, fails?: true}, action: :draw, tenant: "a")

    assert left(grant) == 5
    refute_received {:issue, _issue}
  end

  @tag scenario: "platform/FR-128/S1"
  @tag subject: "platform/FR-128/S1/an-invariant-that-is-off-reads-nothing"
  test "an invariant that is off reads nothing" do
    grant = grant("c", 5)
    reads = reads()

    assert {:ok, %{credits_left: -5}} = draw(grant, 10)
    assert reads.() == 0
    refute_received {:issue, _issue}
  end

  @tag scenario: "platform/FR-128/S1"
  @tag subject: "platform/FR-128/S1/a-sink-that-raises-is-logged-and-the-action"
  test "a sink that raises is logged and the action keeps its result" do
    sink(Failing)
    grant = grant("a", 5)

    log = capture_log(fn -> assert {:ok, %{credits_left: -5}} = draw(grant, 10) end)
    assert log =~ "invariant sink failed: the sink is down"
  end

  defp sink(module) do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Resource.Invariants => [sink: module]
    })
  end

  defp grant(tenant, credits),
    do: Ash.Seed.seed!(SettledGrant, %{tenant_id: tenant, credits_left: credits}, tenant: tenant)

  defp draw(grant, credits, opts \\ []) do
    Ash.update(
      grant,
      %{credits: credits},
      [action: :draw, tenant: grant.tenant_id] ++ opts
    )
  end

  defp left(grant), do: Ash.reload!(grant, tenant: grant.tenant_id).credits_left

  defp reads do
    test = self()
    handler = {__MODULE__, make_ref()}

    :telemetry.attach(
      handler,
      [:lagrange, :resource, :test_repo, :query],
      fn _event, _measure, %{query: query}, _config ->
        if self() == test and query =~ ~r/^SELECT.*invariant_grants/s,
          do: send(test, :read)
      end,
      nil
    )

    fn ->
      :telemetry.detach(handler)
      count(0)
    end
  end

  defp count(n) do
    receive do
      :read -> count(n + 1)
    after
      0 -> n
    end
  end
end
