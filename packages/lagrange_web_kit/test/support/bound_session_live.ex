defmodule LagrangeWeb.Test.BoundSessionLive do
  @moduledoc "A page bound to an organization through the shell's `:member` and `:tenant` hooks."
  use Phoenix.LiveView

  on_mount({AshAuthentication.Phoenix.LiveSession, {:set_otp_app, :lagrange_kernel}})
  on_mount({LagrangeWeb.Shell.Hooks, :member})
  on_mount({LagrangeWeb.Shell.Hooks, :tenant})

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_event("touch", _params, socket), do: {:noreply, socket}

  @impl true
  def render(assigns), do: ~H"<p>bound</p>"
end
