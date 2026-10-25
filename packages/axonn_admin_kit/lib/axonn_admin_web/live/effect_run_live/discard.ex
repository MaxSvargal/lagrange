defmodule AxonnAdminWeb.EffectRunLive.Discard do
  @moduledoc "Stops attempting an effect run."
  @moduledoc tier: :internal
  use AxonnAdminWeb.ItemAction,
    action: :discard,
    label: "Discard",
    icon: "hero-x-circle"
end
