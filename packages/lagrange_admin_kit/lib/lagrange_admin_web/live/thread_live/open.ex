defmodule LagrangeAdminWeb.ThreadLive.Open do
  @moduledoc "Opens `LagrangeAdminWeb.ThreadLive.Page` in place of Backpex's generic show."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.OpenAction, path: "/threads"
end
