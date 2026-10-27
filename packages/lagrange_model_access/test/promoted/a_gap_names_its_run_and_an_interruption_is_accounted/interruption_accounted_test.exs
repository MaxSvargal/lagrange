defmodule Lagrange.Promoted.AGapNamesItsRunAndAnInterruptionIsAccounted.InterruptionAccountedTest do
  @moduledoc """
  Promoted out of the archived change a-gap-names-its-run-and-an-interruption-is-accounted.

  `metering/FR-022/S4` -- a call interrupted after its harness named its
  funder is accounted as an `:unmeterable` row that carries the funder and
  the run, with no quantity and no gap.
  `metering/FR-022/S3` -- a call interrupted before anything named a funder
  is accounted as a gap that names the run, with no row.

  Driven through `Invoke.invoke_metered/5` with a driver double that
  answers a `Cli.Interruption`. A call interrupted after launch is never
  left unrecorded, and nothing records a figure nobody measured.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Metering.AccountingGap
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.ModelAccess.Cli.Interruption
  alias Lagrange.ModelAccess.Cli.Invoke

  @moduletag :capture_log

  defmodule Interrupted do
    @moduledoc false
    @behaviour Lagrange.ModelAccess.Cli.Driver

    @impl true
    def invoke(_prompt, _paths, opts), do: Keyword.fetch!(opts, :answer)
  end

  defp interrupted(events, opts \\ []) do
    run_ref = "run-#{System.unique_integer([:positive])}"
    tenant = "tenant-#{System.unique_integer([:positive])}"

    answer =
      {:error,
       %Interruption{
         reason: {:no_terminal_event, %{exit_status: 143, events: length(events), bytes: 100}},
         events: events
       }}

    assert {:interrupted, _reason, _events} =
             Invoke.invoke_metered(
               Interrupted,
               "prompt",
               %{storage_path: "/tmp/interruption-accounted", cwd: nil},
               Keyword.put(opts, :answer, answer),
               %{tenant_ref: tenant, run_ref: run_ref}
             )

    Oban.drain_queue(queue: :metering_write)
    {tenant, run_ref}
  end

  defp init do
    %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => "ANTHROPIC_API_KEY",
      "model" => "claude-sonnet-4-5-20250929",
      "session_id" => "sess-#{System.unique_integer([:positive])}"
    }
  end

  defp streamed do
    %{
      "type" => "stream_event",
      "event" => %{
        "type" => "content_block_delta",
        "index" => 0,
        "delta" => %{"type" => "text_delta", "text" => "working"}
      }
    }
  end

  defp rows(run_ref) do
    ConsumptionRecord |> Ash.Query.filter(run_ref == ^run_ref) |> Ash.read!(authorize?: false)
  end

  defp gaps(run_ref) do
    AccountingGap |> Ash.Query.filter(run_ref == ^run_ref) |> Ash.read!(authorize?: false)
  end

  describe "metering/FR-022/S4" do
    @tag subject: "Lagrange.ModelAccess.Cli.Invoke/interruption-after-init-line-is"
    test "an interruption after the init line is an :unmeterable row with its funder" do
      {tenant, run_ref} = interrupted([init(), streamed()])

      assert [row] = Enum.filter(rows(run_ref), &(&1.unit == :requests))
      assert row.tenant_ref == tenant
      assert row.measurement == :unmeterable
      assert row.funding_source == :platform_supplied
      assert is_nil(row.quantity)
      assert row.measurement_detail =~ "did not complete"
      assert gaps(run_ref) == []
    end
  end

  describe "metering/FR-022/S3" do
    @tag subject: "Lagrange.ModelAccess.Cli.Invoke/interruption-before-any-init-line"
    test "an interruption before any init line is a gap that names the run" do
      {tenant, run_ref} = interrupted([streamed()])

      assert rows(run_ref) == []
      assert [gap] = gaps(run_ref)
      assert gap.reason == :backend_silent
      assert gap.tenant_ref == tenant
      assert gap.run_ref == run_ref
    end
  end
end
