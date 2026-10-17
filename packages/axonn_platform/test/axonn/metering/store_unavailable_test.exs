defmodule Axonn.Metering.StoreUnavailableTest do
  @moduledoc """
  The metering store being unavailable does not fail the run, and does not
  silently end metering (quickstart Scenario 4, `SC-015`,
  `FR-021a`/`FR-021c`).

  The model call hands its events to `Axonn.ModelAccess.Consumption.record_delegated/3`, a
  plain function call. Both halves of `FR-021a` are asserted on it directly.

    * The call never raises into the model call, whatever it is handed: the
      process holding the harness's reply is the caller.
    * A raise inside it is not silence either: it is logged and recorded as a
      `:write_failed` gap, so the consumption it lost can be found.
  """
  use Axonn.Platform.DataCase, async: true

  import ExUnit.CaptureLog

  # A struct that carries `tenant_ref`. `record_delegated/3`'s attribution
  # clause matches `%{tenant_ref: t}`, which a struct satisfies -- and then
  # `attribution[:run_ref]` raises, because structs do not implement `Access`.
  # It reaches the guard through the real entry point.
  defmodule StructAttribution do
    @moduledoc false
    defstruct [:tenant_ref, :run_ref]
  end

  describe "🔒 recording never raises into the model call (FR-021a)" do
    test "an input that DOES raise inside is logged and recorded as a gap" do
      tenant_ref = "t-#{unique()}"

      log =
        capture_log(fn ->
          assert :ok =
                   Axonn.ModelAccess.Consumption.record_delegated(
                     %StructAttribution{tenant_ref: tenant_ref, run_ref: "r-1"},
                     [result_event()],
                     :completed
                   )
        end)

      assert log =~ "metering: recording a delegated invocation",
             "a raising input produced no suppression log, so it either did not raise " <>
               "any more or escaped the guard"

      assert Enum.any?(gaps_for(tenant_ref), &(&1.reason == :write_failed)),
             "the raise was swallowed with no gap: the consumption it lost is now " <>
               "recorded nowhere, which FR-029e makes undetectable"
    end

    test "merely odd inputs are handled and answer :ok" do
      # The companion to the test above: none of these is an error the caller
      # could act on, so every one answers `:ok`. Kept so a future change that
      # makes one of them escape is visible here rather than only in production.
      capture_log(fn ->
        assert :ok = Axonn.ModelAccess.Consumption.record_delegated(%{}, [], :completed)
        assert :ok = Axonn.ModelAccess.Consumption.record_delegated(:not_a_map, [], :completed)
        assert :ok = Axonn.ModelAccess.Consumption.record_delegated(%{}, :not_a_list, :completed)

        assert :ok =
                 Axonn.ModelAccess.Consumption.record_delegated(%{tenant_ref: 5}, [], :completed)

        assert :ok =
                 Axonn.ModelAccess.Consumption.record_delegated(
                   %{tenant_ref: "t-#{unique()}"},
                   [%{"type" => "result", "usage" => "not a map"}],
                   {:interrupted, :killed}
                 )
      end)
    end

    test "a usage map full of unexpected types answers :ok" do
      capture_log(fn ->
        assert :ok =
                 Axonn.ModelAccess.Consumption.record_delegated(
                   %{tenant_ref: "t-#{unique()}", run_ref: "r-#{unique()}"},
                   [
                     %{
                       "type" => "result",
                       "usage" => %{
                         "input_tokens" => [:weird, :tuple],
                         "output_tokens" => [1, 2, 3]
                       },
                       "total_cost_usd" => "free"
                     }
                   ],
                   :completed
                 )
      end)
    end
  end

  describe "an unattributable unit becomes a gap, not a silence (FR-029e)" do
    test "a call with no attribution records an accounting gap" do
      before = gap_count()

      capture_log(fn ->
        Axonn.ModelAccess.Consumption.record_delegated(%{}, [result_event()], :completed)
      end)

      assert gap_count() == before + 1,
             "consumption with no attribution was dropped rather than recorded as a gap -- " <>
               "FR-029d forbids reconciling against telemetry, so nothing would ever notice"
    end

    test "the gap names why it could not be attributed" do
      capture_log(fn ->
        Axonn.ModelAccess.Consumption.record_delegated(%{}, [], :completed)
      end)

      # ⚠️ Selects the gap by what it is, not by where it landed:
      # `accounting_gaps` is shared and its `:read` declares no sort, so another
      # test's gap may come back last.
      gap =
        Axonn.Metering.list_accounting_gaps!(authorize?: false)
        |> Enum.filter(&(&1.reason == :unidentifiable_unit))
        |> List.last()

      assert gap, "no unattributable-unit gap was recorded at all"
      assert gap.reason == :unidentifiable_unit

      # The detail must name the missing thing (a tenant reference) and say the
      # unit could not be attributed.
      assert gap.reason_detail =~ "tenant reference",
             "the gap does not say WHAT was missing: #{inspect(gap.reason_detail)}"

      assert gap.reason_detail =~ "could not be attributed",
             "the gap does not say the consumption went unattributed: " <>
               inspect(gap.reason_detail)

      assert gap.source == "delegated_cli",
             "the gap is labelled #{inspect(gap.source)}, so anyone reconciling gaps by " <>
               "source would look for the wrong backend"
    end
  end

  defp result_event do
    %{
      "type" => "result",
      "session_id" => "s-#{unique()}",
      "uuid" => "u-#{unique()}",
      "usage" => %{"input_tokens" => 10, "output_tokens" => 2}
    }
  end

  defp gaps_for(tenant_ref) do
    Axonn.Metering.list_accounting_gaps!(authorize?: false)
    |> Enum.filter(&(&1.tenant_ref == tenant_ref))
  end

  defp gap_count, do: length(Axonn.Metering.list_accounting_gaps!(authorize?: false))

  defp unique, do: System.unique_integer([:positive])
end
