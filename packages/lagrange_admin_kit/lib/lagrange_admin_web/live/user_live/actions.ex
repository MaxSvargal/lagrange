defmodule LagrangeAdminWeb.UserLive.Lock do
  @moduledoc """
  Stops the person signing in, and ends every session they have open.
  Their memberships are untouched.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :lock_sign_in,
    label: "Lock sign-in",
    icon: "hero-lock-closed",
    sensitive: true
end

defmodule LagrangeAdminWeb.UserLive.Unlock do
  @moduledoc "Lets a locked person sign in again. Sessions the lock ended stay ended."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :unlock_sign_in,
    label: "Unlock sign-in",
    icon: "hero-lock-open"
end
