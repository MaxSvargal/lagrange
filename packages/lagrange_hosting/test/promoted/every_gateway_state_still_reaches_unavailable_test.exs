# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.EveryGatewayStateStillReachesUnavailableTest do
  @moduledoc """
  `declare-the-lifecycles` S6 — the must-keep-working half of Gateway's
  from-set derivation.

  `mark_unavailable`'s own description says "Reachable from any state," and
  the machine declares that as `from: :*`. A from-set narrower than reality is
  the way this change breaks production (heartbeat loss does not wait for a
  convenient state), so every declared state is exercised here rather than
  inferred from the must-refuse scenario (S1). `contract.yaml` S6.
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag scenario: "Lagrange.Hosting.Beam.Gateway/S6"

  alias Lagrange.Hosting.Beam.Gateway

  defp gateway(overrides \\ %{}) do
    attrs =
      Map.merge(
        %{
          node_name: "gw-#{System.unique_integer([:positive])}@host",
          max_sandboxes: 10,
          memory_total_mb: 8192,
          hardening_available: true
        },
        overrides
      )

    Gateway
    |> Ash.Changeset.for_create(:register, attrs, authorize?: false)
    |> Ash.create!(authorize?: false)
  end

  defp mark_available!(record) do
    record
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!(authorize?: false)
  end

  defp drain!(record) do
    record
    |> Ash.Changeset.for_update(:drain, %{}, authorize?: false)
    |> Ash.update!(authorize?: false)
  end

  for state <- [:joining, :available, :draining] do
    test "a #{state} gateway can still be marked unavailable" do
      record =
        case unquote(state) do
          :joining -> gateway()
          :available -> gateway() |> mark_available!()
          :draining -> gateway() |> mark_available!() |> drain!()
        end

      assert record.status == unquote(state)

      assert {:ok, unavailable} =
               record
               |> Ash.Changeset.for_update(:mark_unavailable, %{}, authorize?: false)
               |> Ash.update(authorize?: false)

      assert unavailable.status == :unavailable
    end
  end

  @tag subject: "Lagrange.Hosting.Beam.Gateway/unavailable-gateway-can-be-marked"
  test "an unavailable gateway can be marked unavailable again" do
    record =
      gateway()
      |> Ash.Changeset.for_update(:mark_unavailable, %{}, authorize?: false)
      |> Ash.update!(authorize?: false)

    assert record.status == :unavailable

    assert {:ok, still_unavailable} =
             record
             |> Ash.Changeset.for_update(:mark_unavailable, %{}, authorize?: false)
             |> Ash.update(authorize?: false)

    assert still_unavailable.status == :unavailable
  end
end
