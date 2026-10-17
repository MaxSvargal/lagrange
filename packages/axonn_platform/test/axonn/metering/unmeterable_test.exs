defmodule Axonn.Metering.UnmeterableTest do
  @moduledoc """
  A backend that reports no usable usage is recorded as `:unmeterable` with no
  quantity -- never as a zero (quickstart Scenario 5, `SC-001`, `FR-028`).

  ## The distinction under test

  "This backend reported nothing" and "this call consumed nothing" must not
  collapse into the same row. Under-reporting is the failure `FR-021` calls
  uncorrectable, so the classification is made on the raw event.

  The classifier is `Axonn.ModelAccess.Cli.Events.extract_usage/1`, fed the
  harness's terminal event. `Axonn.ModelAccess.Usage.present?/2` requires at
  least one token counter to be genuinely present, so an empty map is
  `:unmeterable` while a present zero is measured.

  Fault caught: a classifier that defaults missing counters to 0 (a measured
  zero invented), or one that calls everything unmeterable (nothing metered).
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.TestSupport.Generators

  # `delegated_protocol_test.exs` asserts the same two cases at the protocol
  # level; they stay here too because this file states why the distinction
  # exists and pins the resource-level refusal below.
  describe "🔒 unmeterable is distinguished from zero (FR-028)" do
    test "a terminal event with no usage at all is unmeterable, not a set of zeros" do
      assert :unmeterable = Axonn.ModelAccess.Cli.Events.extract_usage(result_event(nil))
    end

    test "a usage map with no recognised counter is unmeterable" do
      # A `usage` map carrying only `service_tier` would otherwise default
      # every count to 0 and be recorded as a measured-zero run.
      assert :unmeterable =
               Axonn.ModelAccess.Cli.Events.extract_usage(
                 result_event(%{"service_tier" => "standard"})
               )
    end

    test "a genuine measured zero IS measured" do
      # The other half. A classifier that called everything unmeterable would
      # pass the tests above while metering nothing at all.
      assert {:ok, usage} =
               Axonn.ModelAccess.Cli.Events.extract_usage(
                 result_event(%{"input_tokens" => 0, "output_tokens" => 0})
               )

      assert usage.input_tokens == 0
      assert usage.output_tokens == 0

      # The harness reports its own totals, so every measured row says
      # `:self_reported`.
      assert usage.measurement == :self_reported
    end

    test "a non-result event is unmeterable rather than a crash" do
      assert :unmeterable = Axonn.ModelAccess.Cli.Events.extract_usage(%{})

      assert :unmeterable =
               Axonn.ModelAccess.Cli.Events.extract_usage(%{"type" => "system"})
    end
  end

  describe "units are kept separate where they are priced separately" do
    test "cache-read and cache-creation tokens do not collapse into input" do
      # Cache reads and cache writes are priced at their own rates; folding
      # them into input over-charges.
      assert {:ok, usage} =
               Axonn.ModelAccess.Cli.Events.extract_usage(
                 result_event(%{
                   "input_tokens" => 100,
                   "output_tokens" => 20,
                   "cache_read_input_tokens" => 40,
                   "cache_creation_input_tokens" => 10
                 })
               )

      assert usage.input_tokens == 100
      assert usage.output_tokens == 20
      assert usage.cache_read_input_tokens == 40
      assert usage.cache_creation_input_tokens == 10
    end
  end

  # The harness's terminal line. `usage` omitted entirely when `nil`.
  defp result_event(usage) do
    event = %{"type" => "result", "subtype" => "success", "total_cost_usd" => 0.01}

    if usage, do: Map.put(event, "usage", usage), else: event
  end

  describe "🔒 the resource refuses the pair the classifier must not produce" do
    test "an :unmeterable record carrying a quantity is rejected" do
      # Belt and braces: even if a future handler regressed to recording zeros,
      # the resource itself will not store an unmeterable unit with a quantity.
      assert {:error, error} =
               Axonn.Metering.record_consumption(
                 unmeterable_attrs(quantity: Decimal.new(0)),
                 actor: Generators.Accounts.platform_admin()
               )

      assert Exception.message(error) =~ "unmeterable"
    end

    test "an :unmeterable record with no quantity is accepted" do
      assert {:ok, record} =
               Axonn.Metering.record_consumption(
                 unmeterable_attrs(),
                 actor: Generators.Accounts.platform_admin()
               )

      assert record.measurement == :unmeterable
      assert is_nil(record.quantity)
    end
  end

  defp unmeterable_attrs(extra \\ []) do
    unique = System.unique_integer([:positive])

    Enum.into(extra, %{
      source: "delegated_cli",
      source_event_id: "unmeterable-#{unique}",
      key_origin: :backend_reported,
      tenant_ref: "tenant-#{unique}",
      unit: :requests,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :unmeterable,
      measurement_detail: "backend returned no usage"
    })
  end
end
