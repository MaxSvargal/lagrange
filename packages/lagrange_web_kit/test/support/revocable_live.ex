defmodule LagrangeWebKit.RevocableLive do
  @moduledoc "A LiveView that is revocable on the topic its session names."
  use Phoenix.LiveView

  @impl true
  def mount(_params, %{"topic" => topic}, socket) do
    {:ok,
     LagrangeWebKit.LiveAuth.revocable(socket,
       pubsub: LagrangeWebKit.PubSub,
       topic: topic,
       to: "/sign-in"
     )}
  end

  @impl true
  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def render(assigns), do: ~H"<p>signed in</p>"
end
