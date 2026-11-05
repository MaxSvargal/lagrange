if Mix.env() == :test do
  defmodule Lagrange.Engine.Meter.Conformance do
    @moduledoc """
    The suite every `Lagrange.Engine.Meter` adapter is held to
    (`verification/FR-037`), on the `Lagrange.Engine.Port.Conformance` model:

        use MyApp.DataCase, async: true
        use Lagrange.Engine.Meter.Conformance, adapter: MyMeter
    """
    @moduledoc tier: :internal

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        @adapter Keyword.fetch!(opts, :adapter)

        setup do
          {tenant, _scope} = Lagrange.Engine.Test.Glue.impl().tenant()
          %{tenant_id: tenant.id}
        end

        describe "meter conformance (#{inspect(@adapter)})" do
          test "declares the meter behaviour" do
            behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
            assert Lagrange.Engine.Meter in List.flatten(behaviours)
          end

          test "a run with no metered call has spent what it settled at", %{tenant_id: tenant_id} do
            run = %{
              id: Ash.UUIDv7.generate(),
              tenant_id: tenant_id,
              spent_usd: Decimal.new("1.25")
            }

            assert {:ok, spend} = @adapter.run_spend(run)
            assert Decimal.equal?(spend, Decimal.new("1.25"))
          end

          test "a fresh tenant stands within its limit", %{tenant_id: tenant_id} do
            assert {:ok, %{hard_limit?: false}} = @adapter.period_standing(tenant_id)
          end

          test "each recorded lift is read back by its tenant and run, oldest first",
               %{tenant_id: tenant_id} do
            tenant_ref = to_string(tenant_id)
            [first_run, second_run] = for _ <- 1..2, do: Ash.UUIDv7.generate()

            for {run_ref, amount} <- [{first_run, "2.50"}, {second_run, "4"}] do
              assert {:ok, lift} =
                       @adapter.record_spend_authorization(%{
                         tenant_ref: tenant_ref,
                         run_ref: run_ref,
                         lifted_by: :person,
                         actor_ref: nil,
                         amount_usd: amount,
                         reason: "conformance"
                       })

              assert Decimal.equal?(lift.amount_usd, Decimal.new(amount))
            end

            lifts = @adapter.spend_authorizations!(tenant_ref: tenant_ref)
            assert Enum.map(lifts, &to_string(&1.run_ref)) == [first_run, second_run]

            assert [%{amount_usd: amount}] =
                     @adapter.spend_authorizations!(tenant_ref: tenant_ref, run_ref: second_run)

            assert Decimal.equal?(amount, Decimal.new(4))
            assert @adapter.spend_authorizations!(tenant_ref: Ash.UUIDv7.generate()) == []
          end

          test "every plan reads back from its atom and its name, and none from a stranger" do
            plans = @adapter.plans()
            refute Enum.empty?(plans)
            assert Enum.all?(plans, &is_atom/1)

            for plan <- plans do
              assert @adapter.plan(plan) == plan
              assert @adapter.plan(Atom.to_string(plan)) == plan
              assert is_boolean(@adapter.paid_plan?(plan))
            end

            assert @adapter.plan("no-such-plan") == nil
            refute @adapter.paid_plan?("no-such-plan")
            assert Enum.any?(plans, &(not @adapter.paid_plan?(&1)))
          end

          test "a credit is worth a positive amount" do
            assert Decimal.gt?(@adapter.usd_per_credit(), 0)
          end

          test "token units are atoms" do
            units = @adapter.token_units()
            refute Enum.empty?(units)
            assert Enum.all?(units, &is_atom/1)
          end
        end
      end
    end
  end
end
