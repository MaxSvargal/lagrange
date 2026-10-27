defmodule Lagrange.Engine.Run.Spend do
  @moduledoc "The run's budget: reserving, settling, correcting and raising it (`agents/FR-542`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Fragment,
    of: Ash.Resource

  actions do
    # One call's reservation against the run's budget (`metering/FR-034`).
    # The fit is the update's own expression, so concurrent reservations are
    # serialised by the row and never pass the budget together; a reservation
    # that does not fit updates nothing and refuses with `StaleRecord`.
    update :reserve_spend do
      description("Reserves one call's ceiling against the run's budget, if it fits.")
      require_atomic?(true)
      accept([])

      argument :stage_id, :uuid do
        allow_nil?(false)
      end

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(Lagrange.Engine.Changes.FitBudget)
    end

    # Replaces a call's reservation with what it cost.
    update :settle_spend do
      description("Releases a call's reservation and adds what it actually cost.")
      require_atomic?(true)
      accept([])

      argument :stage_id, :uuid do
        allow_nil?(false)
      end

      argument :reserved_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :actual_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(
        atomic_update(
          :reserved_usd,
          expr(
            if reserved_usd - ^arg(:reserved_usd) < 0 do
              0
            else
              reserved_usd - ^arg(:reserved_usd)
            end
          )
        )
      )

      change(atomic_update(:spent_usd, expr(spent_usd + ^arg(:actual_usd))))
    end

    # Raises the spend to the ledger's figure when the ledger reports more
    # than the settled calls (`metering/FR-035`). Never lowers it.
    update :correct_spend do
      description("Raises the run's spend to what the ledger counts, when that is more.")
      require_atomic?(true)
      accept([])

      argument :spent_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(
        atomic_update(
          :spent_usd,
          expr(if spent_usd < ^arg(:spent_usd), do: ^arg(:spent_usd), else: spent_usd)
        )
      )
    end

    # A lift (`metering/FR-037`): the budget rises and the spend
    # authorisation that records who allowed it is written in the same
    # transaction.
    update :raise_budget do
      description("Raises the run's budget and records who authorised it.")
      require_atomic?(false)
      accept([])

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :lifted_by, :atom do
        allow_nil?(false)
        constraints(one_of: [:person, :operator, :upgrade, :renewal, :purchase])
      end

      argument :reason, :string do
        allow_nil?(true)
      end

      argument :actor_ref, :string do
        allow_nil?(true)
      end

      change(atomic_update(:budget_usd, expr(budget_usd + ^arg(:amount_usd))))
      change(Lagrange.Engine.Changes.RecordSpendAuthorization)
    end
  end
end
