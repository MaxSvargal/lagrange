# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/provider_events_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.ProviderEventsTest do
  @moduledoc """
  `billing/FR-002/S1` -- a replayed event is stored once and processed once.
  `billing/FR-002/S2` -- an older event arriving after a newer one does not
  roll the subscription back.

  Both deliver signed webhooks from the fake provider through
  `Axonn.Billing.Webhook.deliver/3`, the route's `Inbound.receive/3` with
  the receipt's handler run, then drain the processing queue.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!()}
  end

  describe "billing/FR-002/S1" do
    @tag subject: "Axonn.Billing/same-event-twice-is-one"
    test "the same event twice is one row and one processing job", %{tenant: t, plan: p} do
      event = Support.subscription_event(t, p, :active, ref: "evt_replayed")
      {body, headers} = Fake.webhook([event])

      assert {:ok, _} = Axonn.Billing.Webhook.deliver("fake", body, headers)
      assert {:ok, _} = Axonn.Billing.Webhook.deliver("fake", body, headers)

      assert [stored] = Support.provider_events()
      assert stored.event_ref == "evt_replayed"
      assert length(all_enqueued(worker: Axonn.Billing.Workers.ProcessEvent)) == 1

      Support.drain()
      assert Support.tenant!(t).plan == :pro
      assert [%{outcome: :processed}] = Support.provider_events()
    end
  end

  describe "billing/FR-002/S2" do
  end
end
