defmodule LagrangeWebKit.RegisterLive do
  @moduledoc "A product's registration page: `LagrangeWeb.Auth.IdentityForm` given the session's `return_to`."
  use Phoenix.LiveView

  @impl true
  def mount(_params, session, socket) do
    {:ok, assign(socket, :return_to, session["return_to"])}
  end

  @impl true
  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <.live_component
      module={LagrangeWeb.Auth.IdentityForm}
      id="register"
      action={:register}
      strategy={AshAuthentication.Info.strategy!(Lagrange.Accounts.User, :password)}
      return_to={@return_to}
    />
    """
  end
end
