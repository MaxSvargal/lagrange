defmodule Axonn.Promoted.AGapNamesItsRunAndAnInterruptionIsAccounted.GapNamesItsRunTest do
  @moduledoc """
  Promoted out of the archived change a-gap-names-its-run-and-an-interruption-is-accounted.

  `metering/FR-032/S1` -- a unit whose write is refused on its last attempt
  becomes a gap that names its run.
  `metering/FR-032/S2` -- a unit the queue refused becomes a gap that names
  its run.
  `metering/FR-032/S3` -- a recording that raised becomes a gap that names
  its run.

  The refusal is a per-token unit carrying a price, which the ledger refuses
  at every attempt; the gap write is production code and the gap is read
  back from the ledger.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  require Ash.Query

  alias Axonn.Metering.AccountingGap

  @moduletag :capture_log

  describe "metering/FR-032/S3" do
    @tag subject: "Axonn.ModelAccess.Consumption/recording-that-raised-leaves-gap"
    test "a recording that raised leaves a gap that names the run" do
      run_ref = "run-#{System.unique_integer([:positive])}"
      tenant = "tenant-#{System.unique_integer([:positive])}"

      # Events no reader can parse: the recording raises and is rescued.
      assert :ok =
               Axonn.ModelAccess.Consumption.record_delegated(
                 %{tenant_ref: tenant, run_ref: run_ref},
                 [:unreadable, 1, nil],
                 :completed
               )

      assert [gap] =
               AccountingGap
               |> Ash.Query.filter(run_ref == ^run_ref)
               |> Ash.read!(authorize?: false)

      assert gap.reason == :write_failed
      assert gap.tenant_ref == tenant
    end
  end
end
