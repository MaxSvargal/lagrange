defmodule Axonn.Metering.CallTotalTest do
  @moduledoc """
  One model call's rows sum to that call's price, and to nothing more.

  A call's price is the price of the **whole model call**. One priced row per
  call: the `:requests` row carries the amount, and the token rows carry counts
  with no amount at all. `SUM(amount)` is how an invoice is reconstructed,
  so it must answer the call's price exactly once.

  Each test drives `Axonn.ModelAccess.Consumption.record_delegated/3` with a harness terminal
  line moving four token counters and reads the stored rows back.

  ⚠️ A per-row assertion cannot see this defect: the call's total on every row
  is correct in isolation and wrong only in the aggregate, so the first test
  sums the amounts.

  Fault caught: the call's price copied onto every unit row, which reads 5x
  here (four token rows plus `:requests`).

  Limit: the expected total is the harness's own `total_cost_usd`, so a wrong
  price is not caught, only a multiplied one.
  """
  use Axonn.Platform.DataCase, async: true
  # guards: e22f3648f, a call's price was copied onto every token row, so SUM over-charged
  # guards: unstated -- a synthesized key is marked as synthesized on its ledger row
  # guards: unstated -- every recorded amount is summable into a call's total

  require Ash.Query

  alias Axonn.Metering
  alias Axonn.TestSupport.Generators

  # The four units the harness's usage map can move. `:reasoning_tokens` has no
  # counter there, so no delegated row carries it.
  @token_units [
    :input_tokens,
    :output_tokens,
    :cached_input_tokens,
    :cache_creation_tokens
  ]

  # All four counters on purpose: the over-charge is proportional to the unit
  # count, so a one-unit fixture measures none of it.
  #
  # ⚠️ The harness's own key spellings: `usage` is snake_case while
  # `modelUsage` is camelCase, and reading the wrong one yields a nil count.
  @harness_usage %{
    "input_tokens" => 1200,
    "output_tokens" => 340,
    "cache_read_input_tokens" => 800,
    "cache_creation_input_tokens" => 256
  }

  # The harness's own price for the whole invocation: a fixture constant, not a
  # computation (see the moduledoc's limit).
  @harness_cost 0.0421

  setup do
    admin = Generators.Accounts.platform_admin()

    %{admin: admin, tenant: "tenant-#{System.unique_integer([:positive])}"}
  end

  describe "🔒 the money a call's rows add up to is the money it cost (FR-029)" do
    test "SUM(amount) over one call equals that call's total", ctx do
      run_ref = meter(ctx.tenant)
      rows = records_for(run_ref, ctx.admin)

      # Guards the assertion below from passing vacuously on a one-row call.
      # The whole defect is a multiplication by the unit count, so a test that
      # ran against a single unit could not see it.
      assert length(rows) >= 4,
             "the fixture produced #{length(rows)} rows; a call with fewer units cannot " <>
               "distinguish a per-call price from a per-unit one"

      expected = expected_total()

      refute Decimal.equal?(expected, Decimal.new(0)),
             "the fixture model prices nothing, so the sum below would assert 0 == 0"

      summed =
        Enum.reduce(rows, Decimal.new(0), fn row, acc ->
          Decimal.add(acc, row.amount || Decimal.new(0))
        end)

      assert Decimal.equal?(summed, expected),
             "one call's rows sum to #{summed} but the call cost #{expected}. " <>
               "#{length(rows)} rows were written and #{Enum.count(rows, & &1.amount)} of " <>
               "them carry an amount; an invoice reconstructed from this ledger " <>
               "over-charges by the unit count (FR-051)"
    end

    test "the price is on the :requests row and the token rows are priceless", ctx do
      run_ref = meter(ctx.tenant)
      rows = records_for(run_ref, ctx.admin)

      assert [%{unit: :requests, currency: "USD"} = priced] = Enum.filter(rows, & &1.amount),
             "expected exactly one priced row per call, got: " <>
               inspect(Enum.map(rows, &{&1.unit, &1.amount}))

      assert Decimal.equal?(priced.amount, expected_total())

      # ⚠️ `quantity` is what the token rows are FOR. Emptying the amount must
      # not empty the count -- a ledger that knows what a call cost but not
      # what it moved cannot answer a tenant asking why.
      for row <- rows, row.unit in @token_units do
        assert is_nil(row.amount),
               "#{row.unit} carries #{row.amount}, which is the whole call's price on one " <>
                 "unit of it"

        assert is_nil(row.currency), "#{row.unit} names a currency for an amount it has none of"
        assert row.quantity, "#{row.unit} lost its count along with its price"
      end

      assert Decimal.equal?(unit_quantity(rows, :input_tokens), Decimal.new(1200))
      assert Decimal.equal?(unit_quantity(rows, :cached_input_tokens), Decimal.new(800))
    end

    test "the :requests row is part of the same call, not a row of its own", ctx do
      # The rows of one call share their leading `source_event_id` segments:
      # the harness's own `(session_id, uuid)` pair, which
      # `delegated_identity/1` suffixes with the unit name. Being the backend's
      # own, it collapses a duplicate the backend reported twice.
      run_ref = meter(ctx.tenant)
      rows = records_for(run_ref, ctx.admin)

      identities =
        rows
        |> Enum.map(fn row ->
          row.source_event_id |> String.split(":") |> Enum.drop(-1) |> Enum.join(":")
        end)
        |> Enum.uniq()

      assert length(identities) == 1,
             "one call produced #{length(identities)} identities, so its priced row cannot be " <>
               "matched to the units it priced: " <> inspect(Enum.map(rows, & &1.source_event_id))

      # The identity is the harness's, not one this side invented. Without this
      # the assertion above would still pass on `Ash.UUID.generate()` -- which
      # `delegated_identity/1` really does fall back to, once per call, so all
      # the rows of one call would share it and nothing would look wrong.
      assert Enum.all?(rows, &(&1.key_origin == :backend_reported)),
             "the identity holding these rows together was minted by the platform, so it " <>
               "cannot collapse a duplicate the harness reported twice"
    end
  end

  describe "🔒 the record refuses to hold the wrong shape at all" do
    test "a token row with an amount is rejected", ctx do
      # This is the part that stops the defect coming back. The handler is one
      # writer; the resource is the constraint, so a second writer -- a
      # backfill, an import, a future backend -- cannot reintroduce it.
      assert {:error, error} =
               Metering.record_consumption(
                 attrs(unit: :input_tokens, amount: Decimal.new("0.42")),
                 actor: ctx.admin
               )

      assert Exception.message(error) =~ "FR-029"
    end

    test "every one of the four token units is refused, not just the first", ctx do
      # A validation written against `:input_tokens` alone would pass the test
      # above while leaving the other units able to carry a per-call price.
      for unit <- @token_units do
        assert {:error, _} =
                 Metering.record_consumption(
                   attrs(unit: unit, amount: Decimal.new("0.42")),
                   actor: ctx.admin
                 ),
               "#{unit} accepted a per-call price"
      end
    end

    test "the refusal is about the amount, not about the unit", ctx do
      # Guards against a validation that simply forbids token rows.
      assert {:ok, _} = Metering.record_consumption(attrs(unit: :input_tokens), actor: ctx.admin)
    end

    test "a :requests row may still carry the price", ctx do
      # And against one that forbids amounts everywhere, which would empty the
      # ledger of money entirely -- silently, since no row would be missing.
      assert {:ok, record} =
               Metering.record_consumption(
                 attrs(unit: :requests, amount: Decimal.new("0.42"), currency: "USD"),
                 actor: ctx.admin
               )

      assert Decimal.equal?(record.amount, Decimal.new("0.42"))
    end
  end

  # A single-backend property: catches the delegated path regressing into
  # per-unit pricing.
  describe "🔒 the one remaining backend prices exactly one row per call" do
    test "delegated CLI prices the :requests row and nothing else", ctx do
      delegated = records_for(meter(ctx.tenant), ctx.admin)

      assert priced_units(delegated) == [:requests]

      assert length(delegated) > 1,
             "the path wrote #{length(delegated)} row(s), so 'exactly one priced row' is " <>
               "trivially true and asserts nothing"
    end
  end

  # ── harness ───────────────────────────────────────────────────────────────

  defp priced_units(rows), do: rows |> Enum.filter(& &1.amount) |> Enum.map(& &1.unit)

  defp unit_quantity(rows, unit), do: Enum.find(rows, &(&1.unit == unit)).quantity

  # The number the harness itself reported (`cost_basis` `:self_reported`).
  # Nothing on this side knows what a call should cost, so this catches the
  # ledger multiplying the price by the unit count, not a wrong price.
  defp expected_total, do: Decimal.from_float(@harness_cost)

  # Records real harness events through the production function the CLI
  # backend calls, then drains the job it enqueued.
  #
  # Through `Axonn.ModelAccess.Consumption.record_delegated/3`, the function the CLI calls.
  # Fidelity to real harness output is `delegated_metering_test.exs`'s subject;
  # here only the shape of what it writes is read.
  defp meter(tenant_ref) do
    run_ref = "run-#{System.unique_integer([:positive])}"

    Axonn.ModelAccess.Consumption.record_delegated(
      %{tenant_ref: tenant_ref, run_ref: run_ref},
      [
        %{
          "type" => "system",
          "subtype" => "init",
          "apiKeySource" => "ANTHROPIC_API_KEY",
          "model" => "claude-sonnet-4-5-20250929",
          "session_id" => "sess-#{System.unique_integer([:positive])}"
        },
        %{
          "type" => "result",
          "subtype" => "success",
          "is_error" => false,
          "session_id" => "sess-#{System.unique_integer([:positive])}",
          "uuid" => Ash.UUID.generate(),
          "total_cost_usd" => @harness_cost,
          "usage" => @harness_usage
        }
      ],
      :completed
    )

    Oban.drain_queue(queue: :metering_write)

    run_ref
  end

  defp records_for(run_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.Query.sort(unit: :asc)
    |> Ash.read!(actor: admin)
  end

  defp attrs(overrides) do
    Map.merge(
      %{
        source: "call-total-#{System.unique_integer([:positive])}",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :platform_synthesized,
        tenant_ref: "tenant-#{System.unique_integer([:positive])}",
        unit: :input_tokens,
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported,
        quantity: Decimal.new(100)
      },
      Map.new(overrides)
    )
  end
end
