defmodule AxonnAdminWeb.EffectRunLive.Discard do
  @moduledoc "Stops attempting an effect run."
  use AxonnAdminWeb.ItemAction,
    action: :discard,
    label: "Discard",
    icon: "hero-x-circle"
end
