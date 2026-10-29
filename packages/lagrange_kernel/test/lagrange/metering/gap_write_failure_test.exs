defmodule Lagrange.Metering.GapWriteFailureTest do
  @moduledoc """
  A unit whose write failed is recorded as a gap, and a gap that cannot be
  written either is logged and kept rather than completed as if it landed
  (`metering/FR-004`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog

  require Ash.Query

  alias Lagrange.Metering
  alias Lagrange.Metering.Workers.MeteringWriter
  alias Lagrange.Platform.TestSupport.Generators

  describe "metering/FR-004: the final attempt of a unit that will not land" do
    @describetag criterion: "metering/FR-004/S1"

    @tag subject: "metering/FR-004/unit-no-tenant-becomes-unidentifiable"
    test "🔒 a unit with no tenant becomes an unidentifiable gap, not nothing" do
      event = "event-#{System.unique_integer([:positive])}"

      assert :ok = perform_job(MeteringWriter, unit(%{"source_event_id" => event}), attempt: 5)

      assert [gap] = gaps(event)
      assert gap.reason == :unidentifiable_unit
      assert is_nil(gap.tenant_ref)
    end

    @tag subject: "metering/FR-004/gap-cannot-written-either-logged"
    test "🔒 a gap that cannot be written either is logged, and the job is not completed" do
      event = "event-#{System.unique_integer([:positive])}"

      # A time no column can hold: the unit's write and the gap's both refuse it.
      args =
        unit(%{
          "source_event_id" => event,
          "tenant_ref" => "tenant-#{System.unique_integer([:positive])}",
          "occurred_at" => "not a time"
        })

      log =
        capture_log(fn ->
          assert {:cancel, {:consumption_lost, _why}} =
                   perform_job(MeteringWriter, args, attempt: 5)
        end)

      assert log =~ "consumption is lost"
      assert log =~ event
      assert gaps(event) == []
    end
  end

  defp unit(fields), do: %{"unit" => Map.merge(%{"source" => "delegated_cli"}, fields)}

  defp gaps(event) do
    Metering.AccountingGap
    |> Ash.Query.filter(source_event_id == ^event)
    |> Ash.read!(actor: Generators.Accounts.platform_admin())
  end
end
