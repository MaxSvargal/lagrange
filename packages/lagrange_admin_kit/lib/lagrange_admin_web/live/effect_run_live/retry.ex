defmodule LagrangeAdminWeb.EffectRunLive.Retry do
  @moduledoc "Makes an effect run pending again, with a fresh attempt budget."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :retry,
    label: "Retry",
    icon: "hero-arrow-path"
end
