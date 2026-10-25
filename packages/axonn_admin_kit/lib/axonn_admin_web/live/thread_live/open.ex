defmodule AxonnAdminWeb.ThreadLive.Open do
  @moduledoc "Opens `AxonnAdminWeb.ThreadLive.Page` in place of Backpex's generic show."
  @moduledoc tier: :internal
  use AxonnAdminWeb.OpenAction, path: "/threads"
end
