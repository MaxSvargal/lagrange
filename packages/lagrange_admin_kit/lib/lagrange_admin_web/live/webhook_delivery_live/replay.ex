defmodule LagrangeAdminWeb.WebhookDeliveryLive.Replay do
  @moduledoc "Sends a delivery's event to its endpoint again, under the same `webhook-id`."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :operator_replay,
    label: "Replay",
    icon: "hero-arrow-path",
    item_argument: :delivery_id
end
