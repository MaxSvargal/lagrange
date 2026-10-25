defmodule AxonnAdminWeb.WebhookDeliveryLive do
  @moduledoc """
  `/webhooks/deliveries`: every tenant's webhook deliveries, filterable by
  status (`webhooks/FR-003`). `Replay` sends a delivery's event again under
  its `webhook-id`.
  """
  @moduledoc tier: :internal
  use AxonnAdminWeb.LiveResource

  alias AxonnAdminWeb.Filters.OneOf
  alias AxonnAdminWeb.WebhookDeliveryLive.Replay

  backpex do
    resource Axonn.Webhooks.Delivery
    layout {AxonnAdminWeb.AdminLayout, :admin}
    singular_name "Webhook delivery"
    plural_name "Webhook deliveries"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :inserted_at do
        label "Recorded"
      end

      field :type
      field :status
      field :attempts

      field :response_code do
        label "Answer"
      end

      field :last_error do
        module Backpex.Fields.Text
        label "Last error"
      end

      field :event_id do
        module Backpex.Fields.Text
        label "Event"
        only([:show])
      end

      field :endpoint_id do
        module Backpex.Fields.Text
        label "Endpoint"
        only([:show])
      end

      field :next_attempt_at do
        label "Next attempt"
        only([:show])
      end

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&AxonnAdminWeb.Links.tenant/1)
      end
    end

    filters do
      filter :status do
        module OneOf
      end
    end

    item_actions do
      action :replay, Replay
    end
  end
end
