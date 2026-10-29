defmodule Lagrange.Metering.NoGatingSurfaceTest do
  @moduledoc """
  Per-run capping is an **explicit absence**, not a silence.

  ## Why an absence needs a test at all

  A cap that no write path moves reports "within limits" for a tenant spending
  without bound, which is worse than no cap: an operator reads the absence of a
  refusal as headroom. The failure mode guarded is **re-arrival**: a counter
  resource, an admission check, or a stated bound on an enforcement path can
  each come back in a change that compiles and passes every other test.

  ## What each assertion is actually protecting

  The resource list is read from the **domain** (`Ash.Domain.Info.resources/1`,
  which codegen, policies and migrations all read), so a resource re-declared
  there fails here whether or not its module file is new.

  The bounds assertion is the half an operator sees: a bound stated for an
  enforcement path that does not exist is read as evidence that spend is being
  bounded.

  ⚠️ This does not assert that capping is unwanted.

  Capping that returns arrives wired into the write path it gates, with a test
  proving a capped run is stopped, and edits this file deliberately.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Metering.Bounds

  describe "🔒 no dormant gating surface remains (metering/FR-005)" do
    @tag criterion: "metering/FR-005/S1"
    @tag subject: "Lagrange.Metering/metering-domain-declares-exactly-resources"
    test "the metering domain declares exactly the resources that are written to" do
      resources = Ash.Domain.Info.resources(Lagrange.Metering)

      assert Enum.sort(resources) ==
               Enum.sort([
                 Lagrange.Metering.ConsumptionRecord,
                 Lagrange.Metering.AccountingGap,
                 Lagrange.Metering.OffboardedTenant,
                 Lagrange.Metering.SpendAuthorization
               ]),
             """
             the metering domain gained or lost a resource. `metering/FR-005` removed
             the gating counter because nothing on the write path consulted it; a
             resource re-declared here is live in codegen, policies and migrations
             regardless of whether anything moves it.
             """
    end

    @tag criterion: "metering/FR-005/S1"
    @tag subject: "Lagrange.Metering/gating-counter-admission-module-loadable"
    test "no gating counter or admission module is loadable" do
      for module <- [
            Lagrange.Metering.GatingCounter,
            Lagrange.Metering.Admission,
            Lagrange.Metering.Changes.ConsumeAllowance,
            Axonn.Workers.MeteringReconciler
          ] do
        refute Code.ensure_loaded?(module), """
        #{inspect(module)} is back. `metering/FR-005` states capping is not provided;
        if it is being provided again, it must be wired into the write path it gates
        with a test proving a capped run is stopped -- and this assertion edited as
        part of that change rather than around it.
        """
      end
    end

    @tag criterion: "metering/FR-005/S1"
    @tag subject: "Lagrange.Metering/bound-stated-enforcement-path-exist"
    test "no bound is stated for an enforcement path that does not exist" do
      # The operator-facing half. A stated overshoot window or reconciliation
      # tolerance reads as evidence something is bounding spend, which is the
      # misreading the counter was removed to prevent.
      assert Bounds.all() |> Map.keys() |> Enum.sort() ==
               [:api_requests_per_minute, :deduplication_window_ms]
    end

    @tag criterion: "metering/FR-005/S1"
    @tag subject: "Lagrange.Metering/read-action-reads-consumption-counter"
    test "no read action reads consumption for a counter's period" do
      # `ConsumptionRecord.for_counter_period` existed so admission could sum a
      # counter's own window. It is the last shape the counter left behind: a
      # read that means nothing without something to compare it against, and
      # that reads to a caller as though a period were being enforced.
      actions =
        Lagrange.Metering.ConsumptionRecord
        |> Ash.Resource.Info.actions()
        |> Enum.map(& &1.name)

      refute :for_counter_period in actions,
             "for_counter_period is back; it sums a window nothing bounds"
    end

    @tag criterion: "metering/FR-005/S1"
    @tag subject: "Lagrange.Metering/oban-queue-configured-metering-reconciler"
    test "no Oban queue is configured for a metering reconciler" do
      # A queue with no worker still starts pollers, and reads as evidence a
      # reconciler exists.
      queues = Application.get_env(:axonn, Oban, []) |> Keyword.get(:queues, [])

      refute Keyword.has_key?(queues, :metering_reconcile),
             "the metering_reconcile queue is back without a worker to run on it"
    end
  end
end
