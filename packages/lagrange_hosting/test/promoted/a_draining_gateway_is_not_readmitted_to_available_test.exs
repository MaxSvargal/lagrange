# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.ADrainingGatewayIsNotReadmittedToAvailableTest do
  @moduledoc """
  `declare-the-lifecycles` S1 — `Sandbox.Beam.Gateway.mark_available` on a
  `:draining` row must be refused.

  Before this change, `mark_available` carried no from-state guard at all: a
  gateway that had been drained for planned removal could be readmitted and
  start receiving placements again, silently undoing the drain. Written to
  FAIL against the pre-change tree so a green run means the edge is enforced,
  not that the test found nothing (`contract.yaml` S1).
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag scenario: "Lagrange.Hosting.Beam.Gateway/S1"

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

  test "a draining gateway cannot be marked available again" do
    draining =
      gateway()
      |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
      |> Ash.update!(authorize?: false)
      |> Ash.Changeset.for_update(:drain, %{}, authorize?: false)
      |> Ash.update!(authorize?: false)

    assert draining.status == :draining

    assert {:error, _} =
             draining
             |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
             |> Ash.update(authorize?: false),
           """
           A `:draining` gateway was readmitted to `:available`.

           A draining gateway is being removed on purpose -- readmitting it
           starts receiving placements again on a host mid-drain, which is the
           write this scenario exists to refuse.
           """
  end
end
