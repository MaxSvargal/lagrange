defmodule LagrangeWeb.Shell.Live.Drafts do
  @moduledoc "The server's word to the `.Draft` hook to forget a key (`LagrangeWeb.Shell.Draft`)."
  @moduledoc tier: :public
  import Phoenix.LiveView, only: [push_event: 3]

  @doc "Tells every `.Draft` holding `key` to forget it."
  @spec clear(Phoenix.LiveView.Socket.t(), String.t() | nil) :: Phoenix.LiveView.Socket.t()
  def clear(socket, nil), do: socket
  def clear(socket, key), do: push_event(socket, "draft:clear", %{key: key})
end
