defmodule Lagrange.Engine.Run.Lease do
  @moduledoc "The run's stage lease: taking, holding, renewing and settling it (`engine/FR-435`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Fragment,
    of: Ash.Resource

  actions do
    # See `Lagrange.Engine.Changes.SettleLapsedStage`, which
    # repeats `:lapsed_stages`' lapse in the update's own filter.
    update :settle_lapsed_stage do
      description("""
      Settles a lapsed stage lease: resumes the stage from its record under a
      new start job, or strands the run once its resumes are spent.
      """)

      require_atomic?(false)

      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(Lagrange.Engine.Changes.SettleLapsedStage)
    end

    # The writes of the stage lease. System
    # actions, called with `authorize?: false` by `Lagrange.Engine.StageRunner`
    # and `Lagrange.Engine.StageLeases`, outside any tenant context.
    #
    # ⚠️ The take is ONE conditional UPDATE with the filter in its own `WHERE`, so
    # two holders racing for one run cannot both match. A refusal
    # (`Ash.Error.Changes.StaleRecord`) means a live lease exists.
    update :take_stage_lease do
      description("""
      Takes the run's stage lease for `holder`. Refused while
      another lease is live; a lease past its expiry is free to take.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(
        filter(
          expr(
            state == :running and
              (is_nil(stage_lease_holder) or stage_lease_expires_at < now())
          )
        )
      )

      change(set_attribute(:stage_lease_holder, arg(:holder)))
      change(set_attribute(:stage_lease_expires_at, &Lagrange.Engine.Run.stage_lease_expiry/0))
    end

    update :hold_stage_lease do
      description("""
      Records `holder`'s lease on the run until `expires_at`, as the stage's
      `:hold_lease` writes it.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      argument :expires_at, :utc_datetime_usec do
        allow_nil?(false)
      end

      change(set_attribute(:stage_lease_holder, arg(:holder)))
      change(set_attribute(:stage_lease_expires_at, arg(:expires_at)))
    end

    # ⚠️ Filtered on the holder, so a renewal by anyone else changes nothing,
    # and a lease the lapsed sweep already cleared stays cleared.
    update :renew_stage_lease do
      description("""
      Moves `holder`'s lease on the run forward by one window. Changes nothing
      for a run whose lease another holder has, or nobody has.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(filter(expr(stage_lease_holder == ^arg(:holder))))
      change(set_attribute(:stage_lease_expires_at, &Lagrange.Engine.Run.stage_lease_expiry/0))
    end

    # A node shutting down cannot finish its stages, and a lease left to run
    # out its window only delays their resume. Ending it now keeps the holder,
    # so the lapsed-stage sweep finds it at once.
    update :expire_stage_lease do
      description("""
      Ends `holder`'s lease on the run now, leaving the holder for the
      lapsed-stage sweep. A node's lease keeper calls it as the node stops.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(filter(expr(stage_lease_holder == ^arg(:holder))))
      change(atomic_update(:stage_lease_expires_at, expr(now())))
    end

    # No holder argument: the callers that must not release another holder's
    # lease filter the query they update (`StageRunner`), and the terminal
    # tail clears whatever lease an ending run held.
    update :release_stage_lease do
      description("""
      Clears the run's stage lease. The stage task calls it as it ends.
      """)

      change(set_attribute(:stage_lease_holder, nil))
      change(set_attribute(:stage_lease_expires_at, nil))
    end
  end
end
