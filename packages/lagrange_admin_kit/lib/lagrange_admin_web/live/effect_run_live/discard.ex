defmodule LagrangeAdminWeb.EffectRunLive.Discard do
  @moduledoc "Stops attempting an effect run."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :discard,
    label: "Discard",
    icon: "hero-x-circle"
end
