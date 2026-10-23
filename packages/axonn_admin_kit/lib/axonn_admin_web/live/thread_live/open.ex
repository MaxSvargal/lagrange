defmodule AxonnAdminWeb.ThreadLive.Open do
  @moduledoc "Opens `AxonnAdminWeb.ThreadLive.Page` in place of Backpex's generic show."
  use AxonnAdminWeb.OpenAction, path: "/threads"
end
