defmodule Lagrange.ModelAccess.GapWriteFailureTest do
  @moduledoc """
  A gap whose write is refused is logged rather than dropped
  (`metering/FR-004`).
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  describe "metering/FR-004: a gap written inline" do
    @describetag criterion: "metering/FR-004/S1"

    @tag subject: "metering/FR-004/refused-gap-write-logged-rather"
    test "🔒 a refused gap write is logged rather than dropped" do
      # A `pid` has no text form for `run_ref`, so the gap an interrupted
      # invocation records is refused.
      log =
        capture_log(fn ->
          assert :ok =
                   Lagrange.ModelAccess.Consumption.record_delegated(
                     %{
                       tenant_ref: "tenant-#{System.unique_integer([:positive])}",
                       run_ref: self()
                     },
                     [],
                     {:interrupted, :killed}
                   )
        end)

      assert log =~ "accounting gap could not be recorded"
    end
  end
end
