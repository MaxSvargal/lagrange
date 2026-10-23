defmodule AxonnAdminWeb.EffectRunLive.Retry do
  @moduledoc "Makes an effect run pending again, with a fresh attempt budget."
  use AxonnAdminWeb.ItemAction,
    action: :retry,
    label: "Retry",
    icon: "hero-arrow-path"
end
