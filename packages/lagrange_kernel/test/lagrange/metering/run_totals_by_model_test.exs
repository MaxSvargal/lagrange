defmodule Lagrange.Metering.RunTotalsByModelTest do
  @moduledoc """
  `Lagrange.Metering.run_totals_by_model/1` sums a run's tokens and cost per
  model in one grouped statement whose size does not grow with the models
  (`admin-console/FR-055`).
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Queries

  alias Lagrange.Metering
  alias Lagrange.Platform.TestSupport.Generators

  defp record(run, model, unit, quantity, amount \\ nil) do
    {:ok, _} =
      Metering.record_consumption(
        %{
          source: "test",
          source_event_id: "evt-#{System.unique_integer([:positive])}",
          key_origin: :backend_reported,
          tenant_ref: "tenant",
          run_ref: run,
          model_ref: model,
          unit: unit,
          backend_kind: :delegated_cli,
          funding_source: :platform_supplied,
          measurement: :self_reported,
          quantity: Decimal.new(quantity),
          amount: amount,
          currency: amount && "USD"
        },
        actor: Generators.Accounts.platform_admin()
      )
  end

  @tag subject: "Lagrange.Metering/run-s-tokens-and-cost-per-model"
  test "a run's tokens and cost per model, in one statement of a fixed size" do
    run = Ecto.UUID.generate()

    record(run, "model-a", :input_tokens, 100)
    record(run, "model-a", :requests, 1, Decimal.new("0.5"))
    record(run, "model-a", :output_tokens, 20)
    record(run, "model-b", :input_tokens, 7)
    record(Ecto.UUID.generate(), "model-a", :input_tokens, 1_000)

    {rows, [%{sql: sql}]} = trace_queries(fn -> Metering.run_totals_by_model(run) end)

    assert [
             %{model: "model-a", tokens: a_tokens, cost: a_cost},
             %{model: "model-b", tokens: b_tokens, cost: nil}
           ] = rows

    assert Decimal.equal?(a_tokens, 120)
    assert Decimal.equal?(a_cost, "0.5")
    assert Decimal.equal?(b_tokens, 7)
    assert sql =~ "GROUP BY"
    assert byte_size(sql) < 500
  end
end
